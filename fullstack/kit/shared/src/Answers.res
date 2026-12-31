/***
Questions, and the server's answers to them, as JSON. A question is a query's
name with its encoded input. `Needs` turns answers into typed data.
*/
type question = {query: string, input: JSON.t}
type t = dict<result<JSON.t, Denied.t>>

let key = ({query, input}) => query ++ " " ++ JSON.stringify(input)
let find = (answers, question) => answers->Dict.get(key(question))
let fromArray = (answered: array<(question, result<JSON.t, Denied.t>)>): t =>
  answered->Array.map(((question, answer)) => (key(question), answer))->Dict.fromArray

let question = Codec.object((s): question => {
  query: s.field("query", Codec.string),
  input: s.field("input", Codec.json),
})

let answer = Codec.variant(answer =>
  switch answer {
  | Ok(_) => "answer"
  | Error(_) => "denied"
  }
, [s => Ok(s.field("value", Codec.json)), s => Error(s.field("why", Denied.codec))])

let codec = Codec.dict(answer)
