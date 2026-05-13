use aiken/collection/list
use aiken/crypto.{VerificationKeyHash}
use aiken/interval.{Finite}
use cardano/address.{Address}
use cardano/assets
use cardano/transaction.{InlineDatum, OutputReference, Transaction}

pub type Split {
  Percent(Int)
  Fixed(Int)
}

pub type Recipient {
  wallet: Address,
  split: Split,
}

pub type LegacyDatum {
  owner: VerificationKeyHash,
  recipients: List<Recipient>,
  deadline: Int,
  checkin_interval: Int,
  last_checkin: Int,
  total_amount: Int,
  minimum_ada: Int,
}

pub type LegacyAction {
  CheckIn
  Payout
  Cancel
}

fn owner_signed(tx: Transaction, owner: VerificationKeyHash) -> Bool {
  list.any(tx.extra_signatories, fn(sig) { sig == owner })
}

fn calc_amount(split: Split, total: Int) -> Int {
  when split is {
    Percent(p) -> total * p / 100
    Fixed(f) -> f
  }
}

fn outputs_to_recipients(
  tx: Transaction,
  recipients: List<Recipient>,
  total: Int,
) -> Bool {
  list.all(
    recipients,
    fn(r) {
      let expected = calc_amount(r.split, total)
      list.any(
        tx.outputs,
        fn(output) {
          let ada_amount = assets.lovelace_of(output.value)
          output.address == r.wallet && ada_amount >= expected
        },
      )
    },
  )
}

fn get_new_datum(
  tx: Transaction,
  utxo: OutputReference,
) -> Option<LegacyDatum> {
  let own_input =
    list.find(tx.inputs, fn(input) { input.output_reference == utxo })
  when own_input is {
    None -> None
    Some(input) -> {
      let own_address = input.output.address
      let own_output =
        list.find(tx.outputs, fn(output) { output.address == own_address })
      when own_output is {
        None -> None
        Some(output) ->
          when output.datum is {
            InlineDatum(raw) -> {
              expect nd: LegacyDatum = raw
              Some(nd)
            }
            _ -> None
          }
      }
    }
  }
}

validator legacy {
  spend(
    datum: Option<LegacyDatum>,
    redeemer: LegacyAction,
    utxo: OutputReference,
    tx: Transaction,
  ) {
    when datum is {
      None -> False
      Some(d) ->
        when redeemer is {
          CheckIn -> {
            let signed = owner_signed(tx, d.owner)
            let new_datum = get_new_datum(tx, utxo)
            when new_datum is {
              None -> False
              Some(nd) -> {
                let deadline_updated =
                  nd.deadline == nd.last_checkin + nd.checkin_interval
                let owner_unchanged = nd.owner == d.owner
                let recipients_unchanged = nd.recipients == d.recipients
                let amount_unchanged = nd.total_amount == d.total_amount
                signed && deadline_updated && owner_unchanged && recipients_unchanged && amount_unchanged
              }
            }
          }
          Cancel -> owner_signed(tx, d.owner)
          Payout -> {
            let deadline_passed =
              when tx.validity_range.lower_bound.bound_type is {
                Finite(t) -> t > d.deadline
                _ -> False
              }
            let amount_ok = d.total_amount >= d.minimum_ada
            let recipients_sum =
              list.foldl(
                d.recipients,
                0,
                fn(r, acc) { acc + calc_amount(r.split, d.total_amount) },
              )
            let sum_ok = recipients_sum == d.total_amount
            let recipients_paid =
              outputs_to_recipients(tx, d.recipients, d.total_amount)
            deadline_passed && amount_ok && sum_ok && recipients_paid
          }
        }
    }
  }
}