/* What the browser can ask of Ticketing and tell it to do. The server's side of
   each is in `TicketingServer.Service`. */

/* Denied as `NotFound` when the viewer may not see it. */
let ticket = Kit.Query.make(
  ~name="ticketing.ticket",
  ~input=Kit.Codec.string,
  ~output=TicketCodec.ticket,
)

/* Those the viewer may see, last changed first. */
let tickets = Kit.Query.make(
  ~name="ticketing.tickets",
  ~input=TicketCodec.filter,
  ~output=Kit.Codec.array(TicketCodec.summary),
)

let desk = Kit.Query.make(
  ~name="ticketing.desk",
  ~input=Kit.Codec.unit,
  ~output=TicketCodec.desk,
)

/* Add every query here: the server checks when it starts that each is answered. */
let queries = [Kit.Query.name(ticket), Kit.Query.name(tickets), Kit.Query.name(desk)]

let commands = Kit.Commands.make(
  ~context="ticketing",
  ~command=TicketCodec.command,
  ~error=TicketCodec.error,
)
