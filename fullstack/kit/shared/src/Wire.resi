/***
What the kit's three URLs say to each other. An app does not use this.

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

let pageId: string
let live: string
let command: string

let answered: Codec.t<answered>
let stale: Codec.t<stale>

type page = {stamp: string, shown: answered}
let page: Codec.t<page>

let questions: Codec.t<array<Answers.question>>

type request = {
  stamp: string,
  context: string,
  command: JSON.t,
  /** The sender's screen, so that the reply can answer it again. */
  questions: array<Answers.question>,
}
let request: Codec.t<request>

type result =
  | Done
  | Refused(JSON.t)
  | Denied(Denied.t)
  | Stale(stale)
  | Crashed(string)

type reply = {result: result, shown: option<answered>}
let reply: Codec.t<reply>
