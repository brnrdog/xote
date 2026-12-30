type t = {
  screen: Router.location => Screen.t,
  denied: Denied.t => Screen.t,
  signIn: Router.location => string,
}

let screen = (app, location, ~fault) =>
  switch app.screen(location) {
  | screen => screen
  | exception error => Screen.denied(Failed(fault(error)))
  }

let denied = (app, denied, connection) =>
  switch app.denied(denied).open_(Answers.fromArray([]), connection) {
  | Ok(opened) => opened
  | Error(_) => JsError.throwWithMessage("The app's `denied` screen must have no needs.")
  }

type shown = {key: string, opened: Screen.opened}

let root = (shown: Signal.t<array<shown>>) =>
  View.For.make({
    each: MaybeSignal.reactive(shown),
    by: ({key}) => key,
    render: ({opened}) => <div class="screen" tabIndex={-1}> {Screen.node(opened)} </div>,
  })
