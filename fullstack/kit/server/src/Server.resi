/***
The kit's server: a function from a request to a response. It renders pages,
keeps open screens up to date and carries out commands. Anything else an app
serves, such as its files and its sign-in form, is a route in the app's `main`.
*/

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
  answers: array<Answer.t<'viewer>>,
  handlers: array<Handler.t<'viewer>>,
  /** A fault. The browser is told the reference and nothing else. */
  log: (~reference: string, string) => unit,
}

type t = {
  handle: Web.Request.t => promise<Web.Response.t>,
  /** Call it after a change that no command made: every open screen is answered
      again. A change without it stays unseen until the next command. */
  changed: unit => unit,
}

/** Throws when a query has no answer, or when a name is used twice. */
let make: config<'viewer> => t

/** 16 hexadecimal digits of SHA-256. For `build`. */
let hash: string => string
