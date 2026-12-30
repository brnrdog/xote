/***
The kit's server: a function from a request to a response. It renders pages,
keeps open screens up to date and carries out commands. Anything else an app
serves, such as its files and its sign-in form, is one of its `routes`.
*/

/** How the server answers one query. */
type answer<'viewer> = {
  query: string,
  /** `None` when the input does not decode. */
  answer: ('viewer, JSON.t) => promise<option<result<JSON.t, Kit.Denied.t>>>,
}

/** The function decides what this viewer may see. Throw for a fault. */
let answer: (
  Kit.Query.t<'input, 'output>,
  ('viewer, 'input) => promise<result<'output, Kit.Denied.t>>,
) => answer<'viewer>

/** How the server carries out a context's commands. One per context. */
type handler<'viewer> = {
  context: string,
  /** `None` when the command does not decode. */
  handle: ('viewer, JSON.t) => promise<option<result<result<unit, JSON.t>, Kit.Denied.t>>>,
}

/** The outer result says whether this viewer may send commands at all. The inner
    one is what the context's rules decided. */
let handler: (
  Kit.Commands.t<'command, 'error>,
  ('viewer, 'command) => promise<result<result<unit, 'error>, Kit.Denied.t>>,
) => handler<'viewer>

/** What the app's HTML document has to hold: `content` inside the element that
    `Client.start` names, and `data` anywhere before the script. `title` is
    plain text, to be escaped. */
type document = {title: string, content: string, data: string}

type config<'viewer> = {
  app: Kit.App.t,
  document: document => string,
  /** Changes when the browser's code changes: a hash of the bundle. */
  build: string,
  /** Who is asking. Called for every request and every message of a stream. */
  viewer: Web.Request.t => promise<'viewer>,
  /** Identity and rights as text. When it changes, open pages reload. */
  viewerKey: 'viewer => string,
  /** The names of every query the app can ask. Checked against `answers`. */
  queries: array<string>,
  answers: array<answer<'viewer>>,
  handlers: array<handler<'viewer>>,
  /** What the app serves besides pages. `None` leaves a request to the kit. Call
      `changed` after a change that no command made. */
  routes: (Web.Request.t, ~changed: unit => unit) => option<promise<Web.Response.t>>,
  /** A fault. The browser is told the reference and nothing else. */
  log: (~reference: string, string) => unit,
}

type t = {
  handle: Web.Request.t => promise<Web.Response.t>,
  /** For a change that neither a command nor a route made, such as one by a
      timer: every open screen is answered again. Without it, such a change stays
      unseen until the next command. */
  changed: unit => unit,
}

/** Throws when a query has no answer, or when a name is used twice. */
let make: config<'viewer> => t

/** 16 hexadecimal digits of SHA-256. For `build`. */
let hash: string => string
