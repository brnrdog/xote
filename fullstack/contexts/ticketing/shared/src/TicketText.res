/* The words of this context. */

let error = (error: Ticket.error) =>
  switch error {
  | Invalid(problems) => problems->Array.map(((_, message)) => message)->Array.join(" ")
  | NoSuchTicket => "This ticket does not exist."
  | TicketClosed => "This ticket has been closed."
  | AgentsOnly => "Only agents can do that."
  | UnknownAgent => "That person is not an agent any more."
  | AlreadyAssigned => "The ticket is already theirs."
  }

let status = (status: Ticket.status) =>
  switch status {
  | Open => "Open"
  | Closed => "Closed"
  }

/* In UTC, so that the server and the browser write the same. */
let time = at =>
  Date.fromTime(at)->Date.toISOString->String.slice(~start=0, ~end=16)->String.replace("T", " ") ++ " UTC"

let assignee = (assignee: option<Ticket.person>) =>
  assignee->Option.mapOr("Nobody", person => person.name)
