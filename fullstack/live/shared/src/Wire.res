/***
What Xote Live's three URLs say to each other. An app does not use this.

- Any page: HTML, with a `page` as JSON in the element `pageId`.
- `GET live?stamp=…&questions=…`: server-sent events. `answers` carries an
  `answered`, first at once and then after each change. `stale` says that the
  page is out of date, and ends the stream.
- `POST command` with a `request`: a `reply`.
*/

/** Orders sets of answers. Numbers compare within one server process. */
type revision = {process: string, number: int}
type answered = {revision: revision, answers: Answers.t}

/** What changed since the page was made: the app, or who is asking. */
type stale = Build | Viewer

let pageId = "page-data"
/** The element around what is rendered. */
let rootId = "root"
let live = "/_live"
let command = "/_command"

let revision = Codec.object((s): revision => {
  process: s.field("process", Codec.string),
  number: s.field("number", Codec.int),
})

let answered = Codec.object((s): answered => {
  revision: s.field("revision", revision),
  answers: s.field("answers", Answers.codec),
})

let stale = Codec.named(stale =>
  switch stale {
  | Build => "build"
  | Viewer => "viewer"
  }
, [Build, Viewer])

type page = {stamp: string, answered: answered}

let page = Codec.object((s): page => {
  stamp: s.field("stamp", Codec.string),
  answered: s.field("answered", answered),
})

let questions = Codec.array(Answers.question)

type request = {
  stamp: string,
  context: string,
  command: JSON.t,
  /** The sender's screen, so that the reply can answer it again. */
  questions: array<Answers.question>,
}

let request = Codec.object(s => {
  stamp: s.field("stamp", Codec.string),
  context: s.field("context", Codec.string),
  command: s.field("command", Codec.json),
  questions: s.field("questions", questions),
})

type result =
  | Done
  | Refused(JSON.t)
  | Denied(Denied.t)
  | Stale(stale)

let result = Codec.variant(result =>
  switch result {
  | Done => "done"
  | Refused(_) => "refused"
  | Denied(_) => "denied"
  | Stale(_) => "stale"
  }
, [
  _ => Done,
  s => Refused(s.field("error", Codec.json)),
  s => Denied(s.field("why", Denied.codec)),
  s => Stale(s.field("what", stale)),
])

type reply = {result: result, answered: option<answered>}

let reply = Codec.object(s => {
  result: s.field("result", result),
  answered: s.field("answered", Codec.option(answered)),
})
