/* The server's `main`. Paths are looked up from where it is started. */

open LiveServer

let db = Sqlite.open_("data/desk.sqlite")
let accounts = AccountsServer.AccountsStore.sqlite(db)
let tickets = TicketingServer.TicketStore.sqlite(db)
await Seed.fill(~accounts, ~tickets)

Server.start(Wiring.config(~accounts, ~sessions=Session.sqlite(db), ~tickets))
