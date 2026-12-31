/* What the browser can ask and tell the server, and how it travels as JSON. */

/* A field that `encode` forgets is a compile error. */
@@warning("+9")

open Guestbook

let entry: Kit.Codec.t<entry> = {
  encode: ({name, text}) => JSON.Object(dict{"name": JSON.String(name), "text": JSON.String(text)}),
  decode: json =>
    switch json {
    | JSON.Object(dict{"name": JSON.String(name), "text": JSON.String(text)}) => Some({name, text})
    | _ => None
    },
}

let entries: Kit.Query.t<unit, array<entry>> = {
  name: "guestbook.entries",
  input: Kit.Codec.unit,
  output: Kit.Codec.array(entry),
}

let nameOfError = error =>
  switch error {
  | NameMissing => "nameMissing"
  | TextMissing => "textMissing"
  }

/* The only command is to sign, so it is an entry. */
let commands: Kit.Commands.t<entry, error> = {
  context: "guestbook",
  command: entry,
  error: Kit.Codec.named(nameOfError, [NameMissing, TextMissing]),
}
