type t<'viewer> = {
  query: string,
  answer: ('viewer, JSON.t) => promise<option<result<JSON.t, Kit.Denied.t>>>,
}

let make = (query: Kit.Query.t<'input, 'output>, answer) => {
  query: query.name,
  answer: async (viewer, json) =>
    switch query.input.decode(json) {
    | None => None
    | Some(input) => Some((await answer(viewer, input))->Result.map(query.output.encode))
    },
}
