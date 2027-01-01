/* What the browser can ask and tell the server, and how it travels as JSON. */

open Guestbook
open Live.Codec

let entry = object(s => {name: s.field("name", string), text: s.field("text", string)})

let entries: Live.Query.t<unit, array<entry>> = {
  name: "guestbook.entries",
  input: unit,
  output: array(entry),
}

let nameOfError = error =>
  switch error {
  | NameMissing => "nameMissing"
  | TextMissing => "textMissing"
  }

/* The only command is to sign, so it is an entry. */
let commands: Live.Commands.t<entry, error> = {
  context: "guestbook",
  command: entry,
  error: named(nameOfError, [NameMissing, TextMissing]),
}
