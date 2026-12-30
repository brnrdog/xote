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

let question: Codec.t<question> = Codec.make(
  ~encode=({query, input}) => JSON.Object(dict{"query": JSON.String(query), "input": input}),
  ~decode=json =>
    switch json {
    | JSON.Object(dict{"query": JSON.String(query), "input": input}) => Some({query, input})
    | _ => None
    },
)

let answer: Codec.t<result<JSON.t, Denied.t>> = Codec.make(
  ~encode=answer =>
    switch answer {
    | Ok(value) => JSON.Object(dict{"answer": value})
    | Error(denied) => JSON.Object(dict{"denied": Denied.codec.encode(denied)})
    },
  ~decode=json =>
    switch json {
    | JSON.Object(dict{"answer": value}) => Some(Ok(value))
    | JSON.Object(dict{"denied": denied}) =>
      Denied.codec.decode(denied)->Option.map(denied => Error(denied))
    | _ => None
    },
)

let codec = Codec.dict(answer)
