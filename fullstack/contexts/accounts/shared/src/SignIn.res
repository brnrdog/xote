/* A plain HTML form, answered by `AccountsServer.Service.signIn` with a page
   load. It works without JavaScript, and nothing of the previous user stays in
   memory. */

@xote.component
let make = (~next: string, ~failed: bool) =>
  <main class="narrow">
    <h1> {"Sign in"} </h1>
    <form method="post" action="/sign-in" class="stack">
      <input type_="hidden" name="next" value={next} />
      <label for_="email"> {"Email"} </label>
      <input id="email" name="email" type_="email" required=true autoComplete="username" />
      <label for_="password"> {"Password"} </label>
      <input
        id="password" name="password" type_="password" required=true autoComplete="current-password"
      />
      <p class="outcome" role="alert"> {failed ? "Email or password is wrong." : ""} </p>
      <button type_="submit"> {"Sign in"} </button>
    </form>
  </main>

let screen = (~next, ~failed) =>
  Kit.Screen.make(
    ~title=_ => "Sign in",
    ~needs=Kit.Needs.none,
    ~view=_ => make({next, failed}),
  )
