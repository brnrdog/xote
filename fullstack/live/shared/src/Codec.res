/***
How a value travels as JSON: Xote's `SSRState.Codec`, with records, variants and
text added. None of `SSRState`'s global state is used.

A shape is described once, and works in both directions:

```rescript
let person = Codec.object((s): person => {
  id: s.field("id", Codec.string),
  name: s.field("name", Codec.string),
})
```

A field that is left out does not compile. For what these cannot say there is
`make`, with an `encode` and a `decode` that you have to keep alike.
*/
include SSRState.Codec

/** For a query that takes no input. */
let unit: t<unit> = {encode: () => JSON.Null, decode: _ => Some()}

/** For what is JSON already. */
let json: t<JSON.t> = {encode: json => json, decode: json => Some(json)}

/** `s.field(name, codec)` stands where the value goes. */
type fields = Shape.fields = {field: 'a. (string, t<'a>) => 'a}

/** A record, as an object. A field that is not given with `s.field` is not sent,
    and whoever decodes gets what stands there. */
let object = (describe: fields => 'a): t<'a> => {
  let shape = Shape.make(describe)
  {
    encode: value => dict{}->Shape.write(shape, value),
    decode: json =>
      switch json {
      | JSON.Object(json) => json->Shape.read(shape)
      | _ => None
      },
  }
}

/** A variant. A case without fields travels as its name, and one with fields as an
    object that has the name as `type`. The compiler sees when `name` has no case
    for a new one. Only a test sees when `cases` has none. */
let variant = (name: 'a => string, cases: array<fields => 'a>): t<'a> => {
  let shapes = cases->Array.map(describe => {
    let shape = Shape.make(describe)
    if shape.places->Array.some(((_, slot)) => slot.name == "type") {
      JsError.throwWithMessage("A field of a variant cannot be called \"type\": the case is.")
    }
    (name(shape.sample), shape)
  })
  let find = wanted =>
    shapes->Array.find(((name, _)) => name == wanted)->Option.map(((_, shape)) => shape)
  if (
    shapes->Array.some(((name, shape)) => find(name)->Option.mapOr(true, found => found !== shape))
  ) {
    JsError.throwWithMessage("Two cases of a codec have the same name.")
  }
  {
    encode: value => {
      let name = name(value)
      switch find(name) {
      | None => JsError.throwWithMessage(`The case "${name}" is not in the list of its codec.`)
      | Some({Shape.places: []}) => JSON.String(name)
      | Some(shape) => dict{"type": JSON.String(name)}->Shape.write(shape, value)
      }
    },
    decode: json =>
      switch json {
      | JSON.String(name) =>
        switch find(name) {
        | Some({Shape.places: [], sample}) => Some(sample)
        | _ => None
        }
      | JSON.Object(dict{"type": JSON.String(name)} as json) =>
        switch find(name) {
        | Some({Shape.places: []}) | None => None
        | Some(shape) => json->Shape.read(shape)
        }
      | _ => None
      },
  }
}

/** A variant whose cases carry nothing: the name of each, and all of them. */
let named = (name, all) => variant(name, all->Array.map(value => _ => value))

/** Decodes JSON text. `None` when the text is not JSON or has another shape. */
let parse = (codec: t<'a>, text: string): option<'a> =>
  switch JSON.parseOrThrow(text) {
  | json => codec.decode(json)
  | exception _ => None
  }

/** Encodes to JSON text. */
let print = (codec: t<'a>, value: 'a): string => JSON.stringify(codec.encode(value))
