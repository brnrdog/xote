/* What the browser can ask of Ticketing and tell it to do. The server's side of
   each is in `TicketingServer.Service`. */

/* Denied as `NotFound` when the viewer may not see it. */
let ticket: Kit.Query.t<string, Ticket.t> = {
  name: "ticketing.ticket",
  input: Kit.Codec.string,
  output: TicketCodec.ticket,
}

/* Those the viewer may see, last changed first. */
let tickets: Kit.Query.t<Ticket.filter, array<Ticket.summary>> = {
  name: "ticketing.tickets",
  input: TicketCodec.filter,
  output: Kit.Codec.array(TicketCodec.summary),
}

let desk: Kit.Query.t<unit, Ticket.desk> = {
  name: "ticketing.desk",
  input: Kit.Codec.unit,
  output: TicketCodec.desk,
}

/* Add every query here: the server checks when it starts that each is answered. */
let queries = [ticket.name, tickets.name, desk.name]

let commands: Kit.Commands.t<Ticket.command, Ticket.error> = {
  context: "ticketing",
  command: TicketCodec.command,
  error: TicketCodec.error,
}
