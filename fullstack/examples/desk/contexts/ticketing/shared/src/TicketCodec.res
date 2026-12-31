/* How tickets and commands travel. What a codec here does not give a `s.field`
   never reaches a browser.

   The compiler asks for every field, and for the name of every case. It does not see
   a case that is missing from a list: `TicketCodec_test` does, with one value of each. */

open Ticket
open! Kit.Codec

let person = object((s): person => {id: s.field("id", string), name: s.field("name", string)})

let statusName = (status: status) =>
  switch status {
  | Open => "open"
  | Closed => "closed"
  }

let status = named(statusName, [Open, Closed])

let priorityName = priority =>
  switch priority {
  | Low => "low"
  | Normal => "normal"
  | High => "high"
  }

let priority = named(priorityName, priorities)

let message = object((s): message => {
  author: s.field("author", person),
  at: s.field("at", float),
  text: s.field("text", string),
})

let summary = object((s): summary => {
  id: s.field("id", string),
  subject: s.field("subject", string),
  customer: s.field("customer", person),
  assignee: s.field("assignee", option(person)),
  status: s.field("status", status),
  priority: s.field("priority", priority),
  updatedAt: s.field("updatedAt", float),
})

let ticket = object((s): Ticket.t => {
  id: s.field("id", string),
  subject: s.field("subject", string),
  customer: s.field("customer", person),
  assignee: s.field("assignee", option(person)),
  status: s.field("status", status),
  priority: s.field("priority", priority),
  updatedAt: s.field("updatedAt", float),
  messages: s.field("messages", array(message)),
})

let assignmentName = assignment =>
  switch assignment {
  | Me => "me"
  | Unassigned => "unassigned"
  }

let assignment = named(assignmentName, [Me, Unassigned])

let filter = object((s): filter => {
  status: s.field("status", option(status)),
  priority: s.field("priority", option(priority)),
  assignment: s.field("assignment", option(assignment)),
  text: s.field("text", string),
})

let actor = variant(actor =>
  switch actor {
  | Agent(_) => "agent"
  | Customer(_) => "customer"
  }
, [s => Agent(s.field("person", person)), s => Customer(s.field("person", person))])

let people = object((s): people => {
  me: s.field("me", actor),
  agents: s.field("agents", array(person)),
})

let draft = object((s): draft => {
  subject: s.field("subject", string),
  text: s.field("text", string),
  priority: s.field("priority", priority),
})

let action = variant(
  action =>
    switch action {
    | OpenNew(_) => "openNew"
    | Assign(_) => "assign"
    | SetPriority(_) => "setPriority"
    | Reply(_) => "reply"
    | Close => "close"
    },
  [
    s => OpenNew(s.field("draft", draft)),
    s => Assign({agentId: s.field("agentId", string)}),
    s => SetPriority({priority: s.field("priority", priority)}),
    s => Reply({text: s.field("text", string)}),
    _ => Close,
  ],
)

let command = object((s): command => {
  ticketId: s.field("ticketId", string),
  action: s.field("action", action),
})

let fieldName = field =>
  switch field {
  | Subject => "subject"
  | Text => "text"
  | ReplyText => "replyText"
  }

let field = named(fieldName, [Subject, Text, ReplyText])

let error = variant(error =>
  switch error {
  | Invalid(_) => "invalid"
  | NoSuchTicket => "noSuchTicket"
  | TicketClosed => "ticketClosed"
  | AgentsOnly => "agentsOnly"
  | UnknownAgent => "unknownAgent"
  | AlreadyAssigned => "alreadyAssigned"
  | AlreadyThatPriority => "alreadyThatPriority"
  | CustomersOnly => "customersOnly"
  | BadId => "badId"
  | AlreadyExists => "alreadyExists"
  }
, [
  s => Invalid(s.field("problems", array(tuple2(field, string)))),
  _ => NoSuchTicket,
  _ => TicketClosed,
  _ => AgentsOnly,
  _ => UnknownAgent,
  _ => AlreadyAssigned,
  _ => AlreadyThatPriority,
  _ => CustomersOnly,
  _ => BadId,
  _ => AlreadyExists,
])
