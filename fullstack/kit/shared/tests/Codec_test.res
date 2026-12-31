open Testing.Test

type size = Small | Large
type inner = {at: float}
type parcel = {
  label: string,
  size: size,
  note: option<string>,
  inner: inner,
  gone: option<option<int>>,
}
type event = Opened | Moved({by: string, parcel: parcel}) | Named(string) | Counted(int, bool)

let size = Codec.named(size =>
  switch size {
  | Small => "small"
  | Large => "large"
  }
, [Small, Large])
let inner = Codec.object(s => {at: s.field("at", Codec.float)})
let parcel = Codec.object(s => {
  label: s.field("name", Codec.string),
  size: s.field("size", size),
  note: s.field("note", Codec.option(Codec.string)),
  inner: s.field("inner", inner),
  gone: s.field("gone", Codec.option(Codec.option(Codec.int))),
})
let nameOf = event =>
  switch event {
  | Opened => "opened"
  | Moved(_) => "moved"
  | Named(_) => "named"
  | Counted(_) => "counted"
  }
let event = Codec.variant(
  nameOf,
  [
    _ => Opened,
    s => Moved({by: s.field("by", Codec.string), parcel: s.field("parcel", parcel)}),
    s => Named(s.field("name", Codec.string)),
    s => Counted(s.field("count", Codec.int), s.field("isLast", Codec.bool)),
  ],
)

let one = {label: "A", size: Large, note: Some(""), inner: {at: 1.5}, gone: Some(Some(0))}
let two = {...one, size: Small, note: None, gone: None}

/* What `JSON.parseOrThrow` would say is wrong is a bug of the test. */
let decode = (codec, text) => codec.Codec.decode(JSON.parseOrThrow(text))
let message = fn =>
  switch fn() {
  | _ => "nothing was thrown"
  | exception JsExn(error) => JsExn.message(error)->Option.getOr("")
  }

test("records and variants survive the trip", () => {
  roundTrip(~encode=parcel.encode, ~decode=parcel.decode, [one, two])
  roundTrip(
    ~encode=event.encode,
    ~decode=event.decode,
    [
      Opened,
      Moved({by: "Ada", parcel: one}),
      Moved({by: "", parcel: two}),
      Named("x"),
      Counted(2, false),
    ],
  )
})

test("what travels has the names of the codec", () => {
  equal(
    Codec.print(parcel, two),
    `{"name":"A","size":"small","note":null,"inner":{"at":1.5},"gone":null}`,
  )
  equal(Codec.print(event, Opened), `"opened"`)
  equal(Codec.print(event, Named("Ben")), `{"type":"named","name":"Ben"}`)
})

test("a value that was decoded shares nothing with the next one", () => {
  let first = parcel->decode(Codec.print(parcel, one))
  let second = parcel->decode(Codec.print(parcel, {...one, label: "B"}))
  equal(first, Some(one))
  equal(second, Some({...one, label: "B"}))
})

test("anything else does not decode", () => {
  [
    `{"name":"A","size":"small","note":null,"inner":{"at":1.5}}`,
    `{"name":1,"size":"small","note":null,"inner":{"at":1.5},"gone":null}`,
    `{"name":"A","size":"huge","note":null,"inner":{"at":1.5},"gone":null}`,
    `{"name":"A","size":"small","note":null,"inner":{},"gone":null}`,
    `[]`,
    `null`,
    `"A"`,
  ]->Array.forEach(text => equal(parcel->decode(text), None))
  [
    `"named"`,
    `"other"`,
    `{"type":"opened"}`,
    `{"type":"other"}`,
    `{"type":"named"}`,
    `{"name":"x"}`,
    `{}`,
    `1`,
  ]->Array.forEach(text => equal(event->decode(text), None))
})

test("a field without `s.field` is not sent", () => {
  let hidden = Codec.object(s => {...two, label: s.field("name", Codec.string)})
  equal(Codec.print(hidden, one), `{"name":"A"}`)
  equal(hidden->decode(`{"name":"B","note":"mine"}`), Some({...two, label: "B"}))
})

test("a mistake in a description is found when the codec is made", () => {
  let twice = () => Codec.object(s => (s.field("a", Codec.int), s.field("a", Codec.int)))
  equal(message(twice), `A codec has two fields with the name "a".`)
  let deeper = () => Codec.object(s => {...one, inner: {at: s.field("at", Codec.float)}})
  equal(
    message(deeper)->String.startsWith(`The field "at" of a codec is not a value of the record`),
    true,
  )
  let changed = () => Codec.object(s => {...one, label: s.field("name", Codec.string) ++ "!"})
  equal(message(changed)->String.startsWith(`The field "name" of a codec is not a value`), true)
  let tagged = () => Codec.variant(nameOf, [s => Named(s.field("type", Codec.string))])
  equal(message(tagged), `A field of a variant cannot be called "type": the case is.`)
  let same = () => Codec.variant(nameOf, [_ => Opened, _ => Opened])
  equal(message(same), "Two cases of a codec have the same name.")
})

test("a case that is missing from the list is named when it is sent", () => {
  let some = Codec.variant(nameOf, [_ => Opened])
  equal(message(() => some.encode(Named("x"))), `The case "named" is not in the list of its codec.`)
})
