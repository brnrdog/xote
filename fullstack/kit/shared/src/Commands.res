type t<'command, 'error> = {
  context: string,
  command: Codec.t<'command>,
  error: Codec.t<'error>,
}

let make = (~context, ~command, ~error) => {context, command, error}
