/* The words of this context. */

let error = (error: Ticket.error) =>
  switch error {
  | Invalid(problems) => problems->Array.map(((_, message)) => message)->Array.join(" ")
  | NoSuchTicket => "This ticket does not exist."
  | TicketClosed => "This ticket has been closed."
  | AgentsOnly => "Only agents can do that."
  | UnknownAgent => "That person is not an agent any more."
  | AlreadyAssigned => "The ticket is already theirs."
  | AlreadyThatPriority => "The ticket already has that priority."
  | CustomersOnly => "Only customers open tickets."
  | BadId => "This ticket could not be given an id. Reload the page and try again."
  | AlreadyExists => "This ticket has already been opened, with another text. It is in your list."
  }

let status = (status: Ticket.status) =>
  switch status {
  | Open => "Open"
  | Closed => "Closed"
  }

let priority = (priority: Ticket.priority) =>
  switch priority {
  | Low => "Low"
  | Normal => "Normal"
  | High => "High"
  }

/* In UTC, so that the server and the browser write the same. */
let time = at =>
  Date.fromTime(at)->Date.toISOString->String.slice(~start=0, ~end=16)->String.replace("T", " ") ++ " UTC"

let assignee = (assignee: option<Ticket.person>) =>
  assignee->Option.mapOr("Nobody", person => person.name)
