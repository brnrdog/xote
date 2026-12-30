/***
A question the browser can ask the server: its name, and the codecs of what it
takes and what it answers. A context declares it once. A screen asks it with
`Needs.ask`, and the server answers it with `Server.answer`.
*/
type t<'input, 'output> = {
  name: string,
  input: Codec.t<'input>,
  output: Codec.t<'output>,
}

let make: (~name: string, ~input: Codec.t<'input>, ~output: Codec.t<'output>) => t<'input, 'output>

let name: t<'input, 'output> => string
