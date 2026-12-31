/* What the support desk's server is made of. `Main` gives it real storage and the
   tests give it storage in memory. */

open KitServer

/* The two places where one context's words become the other's. */
let personOf = ({id, name}: Accounts.User.t): Ticketing.Ticket.person => {id, name}
let actorOf = (user: Accounts.User.t): Ticketing.Ticket.actor =>
  switch user.role {
  | Agent => Agent(personOf(user))
  | Customer => Customer(personOf(user))
  }

let config = (~accounts, ~sessions, ~tickets): Server.config<Accounts.User.t> => {
  let accounts = AccountsServer.Service.make(~store=accounts, ~sessions)
  let ticketing = TicketingServer.Service.make(~store=tickets, ~agents=async () =>
    (await accounts.agents())->Array.map(personOf)
  )
  {
    app: Desk.App.app,
    assets: "examples/desk/shared/dist",
    session: accounts.session,
    contexts: [accounts.context, ticketing->Server.actingAs(actorOf)],
  }
}
