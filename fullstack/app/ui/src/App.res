/* What the app is. The server and the browser start from the same value. */

let screen = location =>
  switch Kit.Location.segments(location) {
  | [] | ["tickets"] => Shell.frame(Ticketing.TicketList.screen(Ticketing.TicketUrl.filterOf(location)))
  | ["tickets", "new"] => Shell.frame(Ticketing.NewTicket.screen)
  | ["tickets", id] => Shell.frame(Ticketing.TicketDetail.screen(id))
  | ["sign-in"] =>
    Accounts.SignIn.screen(
      ~next=location->Kit.Location.param("next")->Option.getOr("/"),
      ~failed=location->Kit.Location.param("failed")->Option.isSome,
    )
  | _ => Kit.Screen.denied(NotFound)
  }

let app: Kit.App.t = {
  screen,
  denied: Shell.denied,
  signIn: location => `/sign-in?next=${encodeURIComponent(location.pathname ++ location.search)}`,
}
