/* Ticketing on the server. It answers the queries of `Ticketing.Api` and carries
 out its commands. The rules are in `Ticketing.Ticket`. */

open LiveServer
open Live.Denied

module Api = Ticketing.Api
module Ticket = Ticketing.Ticket

/* `agents` comes from outside this context: `Wiring` connects it. */
let make = (~store: TicketStore.t, ~agents: unit => promise<array<Ticket.person>>): Server.context<
  Ticket.actor,
> =>
  Server.context(
    ~answers=[
      Server.answer(Api.ticket, async (by, id) =>
        switch await store.find(id) {
        | Some(ticket) if Ticket.canSee(ticket, by) => Ok(ticket)
        | _ => Error(NotFound)
        }
      ),
      Server.answer(Api.tickets, async (by, filter) => Ok(await store.list(~visibleTo=by, filter))),
      Server.answer(Api.people, async (by, ()) =>
        switch by {
        | Ticket.Agent(_) => Ok({Ticket.me: by, agents: await agents()})
        | Customer(_) => Ok({Ticket.me: by, agents: []})
        }
      ),
    ],
    ~commands=Server.commands(Api.commands, async (by, command) => {
      let facts: Ticket.facts = {by, at: Date.now(), agents: await agents()}
      let updated = await store.update(command.ticketId, current =>
        Ticket.decide(current, command, facts)
      )
      updated->Result.map(_ => ())
    }),
  )
