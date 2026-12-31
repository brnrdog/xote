/* The app: the poll, and signing in. */

let screen = location =>
  switch Kit.Location.segments(location) {
  | [] => PollScreen.screen
  | ["sign-in"] => SignIn.screen(~failed=location->Kit.Location.param("failed")->Option.isSome)
  | _ => Kit.Screen.denied(NotFound)
  }

let app: Kit.App.t = {screen, signIn: _ => "/sign-in"}
