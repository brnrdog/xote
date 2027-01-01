/* What the app is. The server and the browser start from the same value. */

let screen = location =>
  switch Live.Location.segments(location) {
  | [] | ["tickets"] =>
    Shell.frame(Ticketing.TicketList.screen(Ticketing.TicketUrl.filterOf(location)))
  | ["tickets", "new"] => Shell.frame(Ticketing.NewTicket.screen)
  | ["tickets", id] => Shell.frame(Ticketing.TicketDetail.screen(id))
  | ["sign-in"] =>
    Accounts.SignIn.screen(
      ~next=location->Live.Location.param("next")->Option.getOr("/"),
      ~failed=location->Live.Location.param("failed")->Option.isSome,
    )
  | _ => Live.Screen.denied(NotFound)
  }

let app: Live.App.t = {
  screen,
  denied: Shell.denied,
  signIn: location => `/sign-in?next=${encodeURIComponent(location.pathname ++ location.search)}`,
}
