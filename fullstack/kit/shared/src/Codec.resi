/***
How a value travels as JSON. This is Xote's `SSRState.Codec`, with `unit` and
text added. None of `SSRState`'s global state is used.

A record or a variant is written by hand with `make`. The compiler checks that
`encode` covers every case, and not that `decode` does: give each codec a test
that encodes and decodes one value per case.
*/
include module type of SSRState.Codec

/** For a query that takes no input. */
let unit: t<unit>

/** Decodes JSON text. `None` when the text is not JSON or has another shape. */
let parse: (t<'a>, string) => option<'a>

/** Encodes to JSON text. */
let print: (t<'a>, 'a) => string
