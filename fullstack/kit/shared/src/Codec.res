/***
How a value travels as JSON. This is Xote's `SSRState.Codec`, with `unit` and
text added. None of `SSRState`'s global state is used.

A record or a variant is written by hand with `make`. The compiler checks that
`encode` covers every case, and not that `decode` does: give each codec a test
that encodes and decodes one value per case.
*/
include SSRState.Codec

/** For a query that takes no input. */
let unit: t<unit> = {encode: () => JSON.Null, decode: _ => Some()}

/** For a variant whose cases carry nothing: the name of each, and all of them. A
    case missing from the list is encoded and not decoded. */
let named = (name: 'a => string, all: array<'a>): t<'a> => {
  encode: value => JSON.String(name(value)),
  decode: json => all->Array.find(value => JSON.String(name(value)) == json),
}

/** Decodes JSON text. `None` when the text is not JSON or has another shape. */
let parse = (codec: t<'a>, text: string): option<'a> =>
  switch JSON.parseOrThrow(text) {
  | json => codec.decode(json)
  | exception _ => None
  }

/** Encodes to JSON text. */
let print = (codec: t<'a>, value: 'a): string => JSON.stringify(codec.encode(value))
