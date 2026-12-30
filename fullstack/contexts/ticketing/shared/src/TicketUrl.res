/* The addresses of this context's screens. `Desk.App.screen` reads them. */

let ticket = id => `/tickets/${encodeURIComponent(id)}`

let list = (filter: Ticket.filter) =>
  switch filter.status {
  | Some(status) => `/tickets?status=${TicketCodec.statusName(status)}`
  | None => "/tickets"
  }

let filterOf = (location): Ticket.filter => {
  status: location->Kit.Location.param("status")->Option.flatMap(TicketCodec.statusOfName),
}
