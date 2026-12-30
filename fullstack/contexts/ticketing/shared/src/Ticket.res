/* Tickets and their rules. Domain module: no signals, no kit, no clock. */

type person = {id: string, name: string}
type actor = Agent(person) | Customer(person)
type status = Open | Closed
type message = {author: person, at: float, text: string}

type t = {
  id: string,
  subject: string,
  customer: person,
  assignee: option<person>,
  status: status,
  /* The first one is what the ticket was opened with. */
  messages: array<message>,
  updatedAt: float,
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

type action =
  | Assign({agentId: string})
  | Reply({text: string})
  | Close

type command = {ticketId: string, action: action}

type field = ReplyText

type error =
  | Invalid(array<(field, string)>)
  | NoSuchTicket
  | TicketClosed
  | AgentsOnly
  | UnknownAgent
  | AlreadyAssigned

let maxReplyLength = 5000

let replyProblems = text =>
  if text->String.trim == "" {
    [(ReplyText, "Write a reply first.")]
  } else if String.length(text) > maxReplyLength {
    [(ReplyText, `Keep it under ${Int.toString(maxReplyLength)} characters.`)]
  } else {
    []
  }

/* What a rule needs to know besides the ticket. */
type facts = {by: actor, at: float, agents: array<person>}

/* Every rule about changing a ticket. The server runs it on what it has stored.
   The browser runs it to see whether to offer a button, and to show a change
   before the server has confirmed it. */
let decide = (current: option<t>, command, facts): result<t, error> =>
  switch current {
  | None => Error(NoSuchTicket)
  /* Said also of a ticket that exists, so that nobody can find out ids. */
  | Some(ticket) if !canSee(ticket, facts.by) => Error(NoSuchTicket)
  | Some({status: Closed}) => Error(TicketClosed)
  | Some(ticket) =>
    let changed = {...ticket, updatedAt: facts.at}
    switch command.action {
    | Assign({agentId}) =>
      switch (facts.by, facts.agents->Array.find(agent => agent.id == agentId)) {
      | (Customer(_), _) => Error(AgentsOnly)
      | (Agent(_), None) => Error(UnknownAgent)
      | (Agent(_), Some(agent)) =>
        ticket.assignee == Some(agent)
          ? Error(AlreadyAssigned)
          : Ok({...changed, assignee: Some(agent)})
      }
    | Reply({text}) =>
      switch replyProblems(text) {
      | [] =>
        let message = {author: personOf(facts.by), at: facts.at, text: text->String.trim}
        Ok({...changed, messages: [...ticket.messages, message]})
      | problems => Error(Invalid(problems))
      }
    | Close => Ok({...changed, status: Closed})
    }
  }

/* Reading */

/* A line of the list. */
type summary = {
  id: string,
  subject: string,
  customer: person,
  assignee: option<person>,
  status: status,
  updatedAt: float,
}

let summary = (ticket: t): summary => {
  id: ticket.id,
  subject: ticket.subject,
  customer: ticket.customer,
  assignee: ticket.assignee,
  status: ticket.status,
  updatedAt: ticket.updatedAt,
}

/* `None` shows both. */
type filter = {status: option<status>}

let matches = (ticket: summary, filter) =>
  switch filter.status {
  | Some(status) => ticket.status == status
  | None => true
  }

/* Who is asking, and whom a ticket can be given to. A customer is told of no
   agents. */
type desk = {me: actor, agents: array<person>}
