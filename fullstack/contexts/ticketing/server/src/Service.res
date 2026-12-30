/* Ticketing on the server. It answers the queries of `Ticketing.Api` and carries
   out its commands. The rules are in `Ticketing.Ticket`. */

open KitServer
open Kit.Denied

module Api = Ticketing.Api
module Ticket = Ticketing.Ticket

type t<'viewer> = {answers: array<Server.answer<'viewer>>, handler: Server.handler<'viewer>}

/* `agents` and `actor` come from outside this context: `main` connects them. */
let make = (
  ~store: TicketStore.t,
  ~agents: unit => promise<array<Ticket.person>>,
  ~actor: 'viewer => option<Ticket.actor>,
): t<'viewer> => {
  let signedIn = async (viewer, next) =>
    switch actor(viewer) {
    | Some(by) => await next(by)
    | None => Error(NotSignedIn)
    }

  {
    answers: [
      Server.answer(Api.ticket, (viewer, id) =>
        viewer->signedIn(async by =>
          switch await store.find(id) {
          | Some(ticket) if Ticket.canSee(ticket, by) => Ok(ticket)
          | _ => Error(NotFound)
          }
        )
      ),
      Server.answer(Api.tickets, (viewer, filter) =>
        viewer->signedIn(async by => Ok(await store.list(~visibleTo=by, filter)))
      ),
      Server.answer(Api.people, (viewer, ()) =>
        viewer->signedIn(async by =>
          switch by {
          | Agent(_) => Ok({Ticket.me: by, agents: await agents()})
          | Customer(_) => Ok({Ticket.me: by, agents: []})
          }
        )
      ),
    ],
    handler: Server.handler(Api.commands, (viewer, command) =>
      viewer->signedIn(async by => {
        let facts: Ticket.facts = {by, at: Date.now(), agents: await agents()}
        let decided = await store.update(command.ticketId, current =>
          Ticket.decide(current, command, facts)
        )
        Ok(decided->Result.map(_ => ()))
      })
    ),
  }
}
