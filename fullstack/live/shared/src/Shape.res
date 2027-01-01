/***
Reads the shape of a record, or of one case of a variant, from a function that
builds it. For `Codec` only.

The function runs once, when the codec is made. Every `field` in it gives a slot in
place of a value, so the result shows which key has which slot. No other code sees a
value with slots in it, which is why the casts here are safe.
*/
module Codec = SSRState.Codec

type fields = {field: 'a. (string, Codec.t<'a>) => 'a}

type slot = {name: string, codec: Codec.t<unknown>}
type t<'a> = {sample: 'a, places: array<(string, slot)>}

external anyCodec: Codec.t<'a> => Codec.t<unknown> = "%identity"
external standsFor: slot => 'a = "%identity"
external entriesOf: 'a => dict<unknown> = "%identity"
external valueOf: dict<unknown> => 'a = "%identity"
external unknown: 'a => unknown = "%identity"

let make = (describe: fields => 'a): t<'a> => {
  let slots = []
  let field = (name, codec) => {
    if slots->Array.some(slot => slot.name == name) {
      JsError.throwWithMessage(`A codec has two fields with the name "${name}".`)
    }
    let slot = {name, codec: anyCodec(codec)}
    slots->Array.push(slot)
    standsFor(slot)
  }
  let sample = describe({field: field})
  let entries = switch Type.Classify.classify(sample) {
  | Object(_) if !Array.isArray(sample) => entriesOf(sample)->Dict.toArray
  | _ => []
  }
  let places =
    entries->Array.filterMap(((key, value)) =>
      slots->Array.find(slot => unknown(slot) === value)->Option.map(slot => (key, slot))
    )
  slots->Array.forEach(slot =>
    if !(places->Array.some(((_, placed)) => placed === slot)) {
      JsError.throwWithMessage(
        `The field "${slot.name}" of a codec is not a value of the record or the case itself. Give what is inside another record a codec of its own.`,
      )
    }
  )
  {sample, places}
}

let write = (json, {places}, value) => {
  let values = entriesOf(value)
  places->Array.forEach(((key, {name, codec})) =>
    json->Dict.set(name, codec.encode(values->Dict.getUnsafe(key)))
  )
  JSON.Object(json)
}

let read = (json, {sample, places}) => {
  let values = entriesOf(sample)->Dict.copy
  let isRead = places->Array.every(((key, {name, codec})) =>
    switch json->Dict.get(name)->Option.flatMap(codec.decode) {
    | Some(value) =>
      values->Dict.set(key, value)
      true
    | None => false
    }
  )
  isRead ? Some(valueOf(values)) : None
}
