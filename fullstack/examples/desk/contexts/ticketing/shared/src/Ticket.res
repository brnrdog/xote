/* Tickets and their rules. Domain module: no signals, no `Live`, no clock. */

type person = {id: string, name: string}
type actor = Agent(person) | Customer(person)
type status = Open | Closed
type priority = Low | Normal | High

/* Every one, in the order they are offered. The compiler does not notice when one
 is missing: `Ticket_test` does. */
let priorities = [Low, Normal, High]

type message = {author: person, at: float, text: string}

/* A line of the list. */
type summary = {
  id: string,
  subject: string,
  customer: person,
  assignee: option<person>,
  status: status,
  priority: priority,
  updatedAt: float,
}

type t = {
  ...summary,
  /* The first one is what the ticket was opened with. */
  messages: array<message>,
}

let canSee = (ticket, actor) =>
  switch actor {
  | Agent(_) => true
  | Customer({id}) => ticket.customer.id == id
  }

let personOf = actor =>
  switch actor {
  | Agent(person) | Customer(person) => person
  }

/* Commands */

/* What a customer fills in to open a ticket. */
type draft = {subject: string, text: string, priority: priority}

type action =
  | OpenNew(draft)
  | Assign({agentId: string})
  | SetPriority({priority: priority})
  | Reply({text: string})
  | Close

/* The id of a new ticket is made by whoever sends `OpenNew`. So the sender knows
 it, and sending the same command again opens nothing twice. */
type command = {ticketId: string, action: action}

type field = Subject | Text | ReplyText

type error =
  | Invalid(array<(field, string)>)
  | NoSuchTicket
  | TicketClosed
  | AgentsOnly
  | UnknownAgent
  | AlreadyAssigned
  | AlreadyThatPriority
  | CustomersOnly
  | BadId
  | AlreadyExists

let maxSubjectLength = 120
let maxTextLength = 5000

let textProblems = (text, ~field, ~missing, ~max) =>
  if text->String.trim == "" {
    [(field, missing)]
  } else if String.length(text) > max {
    [(field, `Use ${Int.toString(max)} characters or fewer.`)]
  } else if text->String.includes("\u0000") {
    /* SQLite would end the text there. */
    [(field, "Remove the character that cannot be shown.")]
  } else {
    []
  }

/* The forms show these while somebody types, and `decide` refuses what has any. */
let replyProblems = textProblems(
  _,
  ~field=ReplyText,
  ~missing="Write a reply first.",
  ~max=maxTextLength,
)
let draftProblems = ({subject, text, priority: _}) =>
  [
    ...subject->textProblems(~field=Subject, ~missing="Give it a subject.", ~max=maxSubjectLength),
    ...text->textProblems(~field=Text, ~missing="Describe the problem.", ~max=maxTextLength),
  ]

let isNewId = id =>
  String.length(id) == 32 &&
    id->String.split("")->Array.every(digit => "0123456789abcdef"->String.includes(digit))

/* What a rule needs to know besides the ticket. */
type facts = {by: actor, at: float, agents: array<person>}

/* Not the priority: an agent may have changed it before the command comes again. */
let isOpenedWith = (ticket: t, {subject, text, priority: _}) =>
  ticket.subject == subject->String.trim &&
    ticket.messages[0]->Option.mapOr(false, first => first.text == text->String.trim)

let openNew = (current, id, draft, {by, at}): result<t, error> =>
  switch (by, current) {
  | (Agent(_), _) => Error(CustomersOnly)
  | (Customer(_), _) if !isNewId(id) => Error(BadId)
  | (Customer(_), Some(ticket)) if !canSee(ticket, by) => Error(NoSuchTicket)
  /* The same command again is fine: the first reply to it may have been lost. */
  | (Customer(_), Some(ticket)) => ticket->isOpenedWith(draft) ? Ok(ticket) : Error(AlreadyExists)
  | (Customer(customer), None) =>
    switch draftProblems(draft) {
    | [] =>
      Ok({
        id,
        subject: draft.subject->String.trim,
        customer,
        assignee: None,
        status: Open,
        priority: draft.priority,
        messages: [{author: customer, at, text: draft.text->String.trim}],
        updatedAt: at,
      })
    | problems => Error(Invalid(problems))
    }
  }

/* Every rule about changing a ticket. The server runs it on what it has stored.
   The browser runs it to see whether to offer a button, and to show a change
   before the server has confirmed it. */
let decide = (current: option<t>, {ticketId, action}, facts): result<t, error> =>
  switch (current, action) {
  | (_, OpenNew(draft)) => openNew(current, ticketId, draft, facts)
  | (None, Assign(_) | SetPriority(_) | Reply(_) | Close) => Error(NoSuchTicket)
  /* Said also of a ticket that exists, so that nobody can find out ids. */
  | (Some(ticket), _) if !canSee(ticket, facts.by) => Error(NoSuchTicket)
  | (Some({status: Closed}), Assign(_) | SetPriority(_) | Reply(_) | Close) => Error(TicketClosed)
  | (Some(ticket), Assign({agentId})) =>
    switch (facts.by, facts.agents->Array.find(agent => agent.id == agentId)) {
    | (Customer(_), _) => Error(AgentsOnly)
    | (Agent(_), None) => Error(UnknownAgent)
    | (Agent(_), Some(agent)) if ticket.assignee == Some(agent) => Error(AlreadyAssigned)
    | (Agent(_), Some(agent)) => Ok({...ticket, assignee: Some(agent), updatedAt: facts.at})
    }
  | (Some(ticket), SetPriority({priority})) =>
    switch facts.by {
    | Customer(_) => Error(AgentsOnly)
    | Agent(_) if ticket.priority == priority => Error(AlreadyThatPriority)
    | Agent(_) => Ok({...ticket, priority, updatedAt: facts.at})
    }
  | (Some(ticket), Reply({text})) =>
    switch replyProblems(text) {
    | [] =>
      let message = {author: personOf(facts.by), at: facts.at, text: text->String.trim}
      Ok({...ticket, messages: [...ticket.messages, message], updatedAt: facts.at})
    | problems => Error(Invalid(problems))
    }
  | (Some(ticket), Close) => Ok({...ticket, status: Closed, updatedAt: facts.at})
  }

/* Reading */

let summary = ({id, subject, customer, assignee, status, priority, updatedAt}: t): summary => {
  id,
  subject,
  customer,
  assignee,
  status,
  priority,
  updatedAt,
}

/* `None` leaves a part out, and so does an empty text. */
type assignment = Me | Unassigned
type filter = {
  status: option<status>,
  priority: option<priority>,
  assignment: option<assignment>,
  text: string,
}

let everything = {status: None, priority: None, assignment: None, text: ""}

let includesText = (ticket: summary, text) =>
  ticket.subject->String.toLowerCase->String.includes(text->String.trim->String.toLowerCase)

let matches = (ticket: summary, filter, ~by) =>
  filter.status->Option.mapOr(true, status => ticket.status == status) &&
  filter.priority->Option.mapOr(true, priority => ticket.priority == priority) &&
  switch filter.assignment {
  | None => true
  | Some(Me) => ticket.assignee->Option.mapOr(false, person => person.id == personOf(by).id)
  | Some(Unassigned) => ticket.assignee == None
  } &&
  ticket->includesText(filter.text)

/* Who is asking, and whom a ticket can be given to. A customer is told of no
 agents. */
type people = {me: actor, agents: array<person>}
