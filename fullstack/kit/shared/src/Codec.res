include SSRState.Codec

let unit: t<unit> = {encode: () => JSON.Null, decode: _ => Some()}

let parse = (codec: t<'a>, text: string): option<'a> =>
  switch JSON.parseOrThrow(text) {
  | json => codec.decode(json)
  | exception _ => None
  }

let print = (codec: t<'a>, value: 'a): string => JSON.stringify(codec.encode(value))
