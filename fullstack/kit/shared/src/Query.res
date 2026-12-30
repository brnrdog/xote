type t<'input, 'output> = {
  name: string,
  input: Codec.t<'input>,
  output: Codec.t<'output>,
}

let make = (~name, ~input, ~output) => {name, input, output}
let name = query => query.name
