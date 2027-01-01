/* A plain HTML form, answered by the server's `People.signIn`. */

@xote.component
let make = (~failed: bool) =>
  <main>
    <h1> {"Sign in"} </h1>
    <form method="post" action="/sign-in" class="stack">
      <label for_="name"> {"Name"} </label>
      <input id="name" name="name" required=true autoComplete="username" />
      <label for_="password"> {"Password"} </label>
      <input
        id="password" name="password" type_="password" required=true autoComplete="current-password"
      />
      <p class="outcome" role="alert"> {failed ? "Name or password is wrong." : ""} </p>
      <button type_="submit"> {"Sign in"} </button>
    </form>
  </main>

let screen = (~failed) =>
  Live.Screen.make(~title=_ => "Sign in", ~needs=Live.Needs.none, ~view=_ => make({failed: failed}))
