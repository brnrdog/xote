/* What the browser can ask of Ticketing and tell it to do. The server's side of
 each is in `TicketingServer.Service`. */

/* Denied as `NotFound` when the viewer may not see it. */
let ticket: Live.Query.t<string, Ticket.t> = {
  name: "ticketing.ticket",
  input: Live.Codec.string,
  output: TicketCodec.ticket,
}

/* Those the viewer may see, last changed first. */
let tickets: Live.Query.t<Ticket.filter, array<Ticket.summary>> = {
  name: "ticketing.tickets",
  input: TicketCodec.filter,
  output: Live.Codec.array(TicketCodec.summary),
}

/* Who is asking, and whom a ticket can be given to. */
let people: Live.Query.t<unit, Ticket.people> = {
  name: "ticketing.people",
  input: Live.Codec.unit,
  output: TicketCodec.people,
}

let commands: Live.Commands.t<Ticket.command, Ticket.error> = {
  context: "ticketing",
  command: TicketCodec.command,
  error: TicketCodec.error,
}
