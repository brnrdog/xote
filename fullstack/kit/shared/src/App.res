type t = {
  screen: Router.location => Screen.t,
  denied: Denied.t => Screen.t,
  signIn: Router.location => string,
}

let screen = (app, location) =>
  switch app.screen(location) {
  | screen => Ok(screen)
  | exception error => Error(error)
  }

let denied = (app, denied, connection) =>
  switch app.denied(denied).open_(Answers.empty, connection) {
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
