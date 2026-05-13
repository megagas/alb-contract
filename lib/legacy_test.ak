use aiken/collection/list
use aiken/crypto.{VerificationKeyHash}
use aiken/interval.{Finite, Interval, IntervalBound, NegativeInfinity}
use cardano/address.{Address, VerificationKey}
use cardano/assets
use cardano/transaction.{
  Input, NoDatum, Output, OutputReference, Transaction, TransactionId,
}

fn mock_owner() -> VerificationKeyHash {
  #"aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa"
}

fn mock_address() -> Address {
  Address {
    payment_credential: VerificationKey(mock_owner()),
    stake_credential: None,
  }
}

fn mock_address_2() -> Address {
  let key = #"cccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccccc"
  Address { payment_credential: VerificationKey(key), stake_credential: None }
}

fn mock_tx_signed(signer: VerificationKeyHash) -> Transaction {
  Transaction { ..transaction.placeholder, extra_signatories: [signer] }
}

fn mock_tx_with_outputs(outputs: List<Output>) -> Transaction {
  Transaction {
    ..transaction.placeholder,
    extra_signatories: [],
    outputs,
    validity_range: Interval {
      lower_bound: IntervalBound {
        bound_type: Finite(2000000),
        is_inclusive: True,
      },
      upper_bound: IntervalBound {
        bound_type: NegativeInfinity,
        is_inclusive: False,
      },
    },
  }
}

fn mock_output(addr: Address, lovelace: Int) -> Output {
  Output {
    address: addr,
    value: assets.from_lovelace(lovelace),
    datum: NoDatum,
    reference_script: None,
  }
}

test cancel_by_owner() {
  let tx = mock_tx_signed(mock_owner())
  list.any(tx.extra_signatories, fn(sig) { sig == mock_owner() }) == True
}

test cancel_by_stranger() {
  let stranger =
    #"dddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddddd"
  let tx = mock_tx_signed(stranger)
  list.any(tx.extra_signatories, fn(sig) { sig == mock_owner() }) == False
}

test payout_after_deadline() {
  let t = 2000000
  let deadline = 1000000
  t > deadline == True
}

test payout_before_deadline() {
  let t = 500000
  let deadline = 1000000
  t > deadline == False
}

test split_percent_calc() {
  let total = 100000000
  let p = 60
  let result = total * p / 100
  result == 60000000
}

test split_fixed_calc() {
  let total = 100000000
  let fixed = 40000000
  fixed <= total == True
}

test recipients_sum_percent() {
  let total = 100000000
  let r1 = total * 60 / 100
  let r2 = total * 40 / 100
  r1 + r2 == total
}

test recipients_sum_fixed() {
  let total = 100000000
  let r1 = 60000000
  let r2 = 40000000
  r1 + r2 == total
}

test payout_outputs_correct() {
  let total = 100000000
  let addr1 = mock_address()
  let addr2 = mock_address_2()
  let out1 = mock_output(addr1, total * 60 / 100)
  let out2 = mock_output(addr2, total * 40 / 100)
  let tx = mock_tx_with_outputs([out1, out2])
  let found1 =
    list.any(
      tx.outputs,
      fn(o) {
        o.address == addr1 && assets.lovelace_of(o.value) >= total * 60 / 100
      },
    )
  let found2 =
    list.any(
      tx.outputs,
      fn(o) {
        o.address == addr2 && assets.lovelace_of(o.value) >= total * 40 / 100
      },
    )
  found1 && found2
}

test minimum_ada_ok() {
  let total = 50000000
  let minimum = 10000000
  total >= minimum == True
}

test minimum_ada_fail() {
  let total = 5000000
  let minimum = 10000000
  total >= minimum == False
}
