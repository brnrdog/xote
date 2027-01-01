/* The app: the poll, and signing in. */

let screen = location =>
  switch Live.Location.segments(location) {
  | [] => PollScreen.screen
  | ["sign-in"] => SignIn.screen(~failed=location->Live.Location.param("failed")->Option.isSome)
  | _ => Live.Screen.denied(NotFound)
  }

let app: Live.App.t = {screen, signIn: _ => "/sign-in"}
