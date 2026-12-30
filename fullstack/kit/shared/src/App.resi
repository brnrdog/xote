/***
What an app is, for both the server and the browser. `Client.start` and
`Server.make` take the same value.
*/
type t = {
  /** The routes: which screen a location shows. */
  screen: Router.location => Screen.t,
  /** What to show instead when a question was denied. Must have no needs. */
  denied: Denied.t => Screen.t,
  /** Where to send a visitor who is not signed in and has to be. */
  signIn: Router.location => string,
}

/* What follows is for `Client` and the server. */

/** `screen`, with an exception as `Error`. */
let screen: (t, Router.location) => result<Screen.t, exn>
let denied: (t, Denied.t, Connection.t) => Screen.opened

/** A screen on show. A new key is a new screen. */
type shown = {key: string, opened: Screen.opened}

/** The outermost element. A keyed list of one, because hydration adopts the rows
    of a keyed list and rebuilds what is under a condition. */
let root: Signal.t<array<shown>> => View.node
