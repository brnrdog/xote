/* The whole server, wired by hand. `Main` calls it with real storage and the
   tests with storage in memory. */

open KitServer

module Service = AccountsServer.Service

/* The two places where one context's words become the other's. */
let personOf = ({id, name}: Accounts.User.t): Ticketing.Ticket.person => {id, name}
let actorOf = (user: Accounts.User.t): Ticketing.Ticket.actor =>
  switch user.role {
  | Agent => Agent(personOf(user))
  | Customer => Customer(personOf(user))
  }

let make = (
  ~accountsStore: AccountsServer.AccountsStore.t,
  ~ticketStore: TicketingServer.TicketStore.t,
  ~assets: Assets.t,
  ~secureCookies: bool,
  ~log: (~reference: string, string) => unit,
): (Web.Request.t => promise<Web.Response.t>) => {
  let accounts = Service.make(~store=accountsStore, ~secureCookies)
  let ticketing = TicketingServer.Service.make(
    ~store=ticketStore,
    ~agents=async () => (await accounts.agents())->Array.map(personOf),
    ~actor=viewer => viewer->Option.map(actorOf),
  )
  let server = Server.make({
    app: Desk.App.app,
    document: document => Document.make(~build=assets.build, document),
    build: assets.build,
    viewer: accounts.viewer,
    viewerKey: Accounts.User.key,
    queries: [...Accounts.Api.queries, ...Ticketing.Api.queries],
    answers: [...accounts.answers, ...ticketing.answers],
    handlers: [ticketing.handler],
    routes: (request, ~changed) =>
      switch (request.method, Web.url(request).pathname) {
      | ("POST", "/sign-in") => Some(accounts.signIn(request, ~changed))
      | ("POST", "/sign-out") => Some(accounts.signOut(request, ~changed))
      | ("GET", path) if path->String.startsWith("/assets/") =>
        Some(Promise.resolve(assets.serve(path)))
      | _ => None
      },
    log,
  })
  server.handle
}
