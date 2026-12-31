/* The rule. It runs in the browser and on the server. */

type entry = {name: string, text: string}
type error = NameMissing | TextMissing

let sign = entry =>
  switch {name: String.trim(entry.name), text: String.trim(entry.text)} {
  | {name: ""} => Error(NameMissing)
  | {text: ""} => Error(TextMissing)
  | entry => Ok(entry)
  }
