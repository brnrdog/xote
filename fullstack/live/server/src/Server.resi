/***
An app's server. The whole of a small one is

```rescript
LiveServer.Server.start({
  app: Notes.App.app,
  assets: "ui/dist",
  session: Session.none,
  contexts: [notes],
})
```

`start` listens, and `make` is the same server as a function from a request to a
response, for tests. It renders pages, answers open screens again after every
change, carries out commands and serves files.
*/

/**
What one part of an app does on the server. `'actor` is whoever acts, in the
words of that part. A visitor who is not signed in is not one.
*/
type context<'actor>

/** How the server answers one query. */
type answer<'actor>
/** How the server carries out a context's commands. */
type commands<'actor>
/** What answers one HTML form. */
type route

let context: (
  ~answers: array<answer<'actor>>=?,
  ~commands: commands<'actor>=?,
  ~routes: array<route>=?,
) => context<'actor>

/** The function decides what this actor may see. A visitor gets `NotSignedIn`
    without it being called. Throw for a fault. */
let answer: (
  Live.Query.t<'input, 'output>,
  ('actor, 'input) => promise<result<'output, Live.Denied.t>>,
) => answer<'actor>

/** An answer for visitors too: they are `None`. */
let publicAnswer: (
  Live.Query.t<'input, 'output>,
  (option<'actor>, 'input) => promise<result<'output, Live.Denied.t>>,
) => answer<'actor>

/** The function applies the context's rules and stores what they allow. `Ok()`
    says that it is stored. It is `unit` so that a refusal inside an `Ok`, or an
    `await` left out, does not compile. Throw, or reject, for a fault. A visitor's
    command is denied without calling it. */
let commands: (
  Live.Commands.t<'command, 'error>,
  ('actor, 'command) => promise<result<unit, 'error>>,
) => commands<'actor>

/**
A plain HTML form that is answered with another page, for what a command cannot
do, such as setting a cookie. **Anybody can send it**: the function is not told
who, and nobody was asked to sign in. Give `Ok` when something changed: open screens are
answered again. Give `Error` when nothing did. A form from another site gets a
403 before the function is called. The path starts with "/". The second argument reads a field, `""` when
it is not there.
*/
let publicPost: (
  string,
  (Web.Request.t, string => string) => promise<result<Web.Response.t, Web.Response.t>>,
) => route

/** Puts a context into an app that has its own idea of a user:
    `billing->Server.actingAs(user => …)`. */
let actingAs: (context<'actor>, 'user => 'actor) => context<'user>

type config<'user> = {
  app: Live.App.t,
  /** The directory with `client.js`, and `client.css` if there is one, looked up
      from where the process was started. Its scripts, styles, images and fonts
      are served under `/assets/`. */
  assets: string,
  session: Session.t<'user>,
  contexts: array<context<'user>>,
  /** The language of the pages. English if left out. */
  lang?: string,
  /** HTML to add to the head of every page. It is not escaped. Pages load
      nothing from other sites and run no inline script: the headers forbid it. */
  head?: string,
  /** Told of every fault. The browser gets the reference and nothing else.
      Writes to stderr if left out. */
  log?: (~reference: string, string) => unit,
}

/** Throws when `assets` has no script, or a name is used twice. */
let make: config<'user> => Web.Request.t => promise<Web.Response.t>

/** Listens on `HOST` and `PORT` of the environment, or `127.0.0.1` and 3000, and
    prints the address. Port 0 picks a free one. */
let start: config<'user> => unit
