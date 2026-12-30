/***
Questions, and the server's answers to them, as JSON. A question is a query's
name with its encoded input. `Needs` turns answers into typed data.
*/
type question = {query: string, input: JSON.t}

type t

let empty: t
let find: (t, question) => option<result<JSON.t, Denied.t>>
let fromArray: array<(question, result<JSON.t, Denied.t>)> => t

let question: Codec.t<question>
let codec: Codec.t<t>
