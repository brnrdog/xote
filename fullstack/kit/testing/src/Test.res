/* Node's own test runner. */
@module("node:test") external test: (string, unit => unit) => unit = "test"
@module("node:test") external testAsync: (string, unit => promise<unit>) => unit = "test"
@module("node:assert/strict") external equal: ('a, 'a) => unit = "deepEqual"

/* A codec must give back what it was given, for one value of each case. */
let roundTrip = (~encode: 'a => JSON.t, ~decode: JSON.t => option<'a>, values: array<'a>) =>
  values->Array.forEach(value =>
    equal(
      value->encode->JSON.stringify->JSON.parseOrThrow->decode,
      Some(value),
    )
  )
