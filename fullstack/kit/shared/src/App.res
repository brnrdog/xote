/***
What an app is, for both the server and the browser. `Client.start` and
`Server.make` take the same value.
*/
type t = {
  /** The routes: which screen a location shows. Use `Screen.denied(NotFound)`
      for an address there is no screen for. */
  screen: Router.location => Screen.t,
  /** What to show instead when a question was denied. Must have no needs. A plain
      message if left out. */
  denied?: Denied.t => Screen.t,
  /** Where to send a visitor who is not signed in and has to be. Without it they
      get the `denied` screen. */
  signIn?: Router.location => string,
}

/* What follows is for `Client` and the server. */

/** If the app's function throws, `fault` logs it and gives a reference. */
let screen = (app, location, ~fault) =>
  switch app.screen(location) {
  | screen => screen
  | exception error => Screen.denied(Failed(fault(error)))
  }

/** Where to send a visitor at this address. `None` without a `signIn`, or if they
    are there already: a sign-in screen that needs somebody signed in would lead
    to itself for ever. */
let signInFrom = (app, location: Router.location) =>
  app.signIn
  ->Option.map(signIn => signIn(location))
  ->Option.filter(address => address->String.split("?")->Array.get(0) != Some(location.pathname))

let plain = denied => {
  let title = switch denied {
  | Denied.NotFound => "Not found"
  | NotSignedIn => "Not signed in"
  | Failed(reference) => `Something went wrong. Reference: ${reference}`
  }
  Screen.make(
    ~title=_ => title,
    ~needs=Needs.none,
    ~view=_ =>
      <main>
        <h1> {View.text(title)} </h1>
      </main>,
  )
}

let denied = (app, denied, connection) =>
  switch (app.denied->Option.getOr(plain))(denied).open_(Answers.fromArray([]), connection) {
  | Ok(opened) => opened
  | Error(_) => JsError.throwWithMessage("The app's `denied` screen must have no needs.")
  }

/** A screen on show. A new key is a new screen. */
type shown = {key: string, opened: Screen.opened}

/** The outermost element. A keyed list of one, because hydration adopts the rows
    of a keyed list and rebuilds what is under a condition. */
let root = (shown: Signal.t<array<shown>>) =>
  View.For.make({
    each: MaybeSignal.reactive(shown),
    by: ({key}) => key,
    render: ({opened}) => <div class="screen" tabIndex={-1}> {Screen.node(opened)} </div>,
  })
