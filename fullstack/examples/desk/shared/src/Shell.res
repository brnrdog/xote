/* What surrounds every screen: who is signed in, and how the page is doing. */

module Header = {
  @xote.component
  let make = (~page: Live.Page.t<Accounts.User.t>) =>
    <header class="bar">
      <Router.Link to="/tickets" class="brand"> {View.text("Support desk")} </Router.Link>
      <span class="who">
        {`${Signal.get(page.data).name} (${Accounts.User.roleName(Signal.get(page.data).role)})`}
      </span>
      <form method="post" action="/sign-out">
        <button type_="submit" class="plain"> {"Sign out"} </button>
      </form>
    </header>
}

module Status = {
  let text = (status: Live.Connection.status) =>
    switch status {
    | Settled => ""
    | Loading => "Loading…"
    | Offline => "The server cannot be reached or is in trouble. Trying again…"
    | Outdated => "A new version is out. Your changes are not saved until you reload the page."
    }

  @xote.component
  let make = (~page: Live.Page.t<Accounts.User.t>) =>
    <div class="status">
      <p role="status"> {text(Signal.get(page.status))} </p>

      /* An empty address is the page itself. */
      <a href="" hidden={() => Signal.get(page.status) != Outdated}> {"Reload"} </a>
    </div>
}

let frame = screen =>
  screen->Live.Screen.frame(~needs=Live.Needs.ask(Accounts.Api.me, ()), ~view=(page, content) =>
    <div>
      <Header page />
      <Status page />
      {content}
    </div>
  )

let message = (~title, ~text) =>
  Live.Screen.make(
    ~title=_ => title,
    ~needs=Live.Needs.none,
    ~view=_ =>
      <main class="narrow">
        <h1> {View.text(title)} </h1>
        <p> {View.text(text)} </p>
        <p>
          <a href="/tickets"> {View.text("Go to the tickets")} </a>
        </p>
      </main>,
  )

/* Shown when a screen could not be. */
let denied = (denied: Live.Denied.t) =>
  switch denied {
  | NotFound => message(~title="Not found", ~text="There is nothing here, or you may not see it.")
  | NotSignedIn => message(~title="Not signed in", ~text="Taking you to the sign-in page.")
  | Failed(reference) =>
    message(~title="Something went wrong", ~text=`Try again. Reference: ${reference}`)
  }
