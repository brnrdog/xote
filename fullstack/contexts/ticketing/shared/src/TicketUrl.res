/* The addresses of this context's screens. The app's `App.screen` reads them. */

let ticket = id => `/tickets/${encodeURIComponent(id)}`
let new = "/tickets/new"
let tickets = "/tickets"

/* The names are also those of the fields of the search form in `TicketList`. */
let status = "status"
let assignee = "assignee"
let text = "q"

let search = (filter: Ticket.filter) => {
  let params =
    [
      (status, filter.status->Option.mapOr("", TicketCodec.statusName(_))),
      (assignee, filter.assignment->Option.mapOr("", TicketCodec.assignmentName(_))),
      (text, filter.text),
    ]
    ->Array.filter(((_, value)) => value != "")
    ->Array.map(((name, value)) => `${name}=${encodeURIComponent(value)}`)
  params == [] ? "" : `?${params->Array.join("&")}`
}
let list = filter => tickets ++ search(filter)

let filterOf = (location): Ticket.filter => {
  let param = name => location->Kit.Location.param(name)
  {
    status: param(status)->Option.flatMap(TicketCodec.statusOfName),
    assignment: param(assignee)->Option.flatMap(TicketCodec.assignmentOfName),
    text: param(text)->Option.getOr("")->String.trim,
  }
}
