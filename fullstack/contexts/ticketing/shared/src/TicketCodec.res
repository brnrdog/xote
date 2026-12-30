/* How tickets and commands travel. What `encode` leaves out never reaches a
   browser, so that is said field by field: each takes its whole record apart, and
   the compiler refuses a pattern that omits a field. Write `field: _` for one that
   stays on the server.

   `decode` must know every case `encode` does. The compiler does not check that,
   `TicketCodec_test` does with one value of each. */
@@warning("+9")

module Codec = Kit.Codec
open Ticket

let person: Codec.t<person> = Codec.make(
  ~encode=({id, name}) => JSON.Object(dict{"id": JSON.String(id), "name": JSON.String(name)}),
  ~decode=json =>
    switch json {
    | JSON.Object(dict{"id": JSON.String(id), "name": JSON.String(name)}) => Some({id, name})
    | _ => None
    },
)
let assignee = Codec.option(person)

let statusName = (status: status) =>
  switch status {
  | Open => "open"
  | Closed => "closed"
  }

let status = Codec.named(statusName, [Open, Closed])

let priorityName = priority =>
  switch priority {
  | Low => "low"
  | Normal => "normal"
  | High => "high"
  }

let priority = Codec.named(priorityName, priorities)

let message: Codec.t<message> = Codec.make(
  ~encode=({author, at, text}: message) => JSON.Object(
    dict{
      "author": person.encode(author),
      "at": JSON.Number(at),
      "text": JSON.String(text),
    },
  ),
  ~decode=json =>
    switch json {
    | JSON.Object(dict{"author": author, "at": JSON.Number(at), "text": JSON.String(text)}) =>
      person.decode(author)->Option.map((author): message => {author, at, text})
    | _ => None
    },
)
let messages = Codec.array(message)

let summary: Codec.t<summary> = Codec.make(
  ~encode=(
    {id, subject, customer, assignee: to_, status: state, priority: level, updatedAt}: summary,
  ) => JSON.Object(
    dict{
      "id": JSON.String(id),
      "subject": JSON.String(subject),
      "customer": person.encode(customer),
      "assignee": assignee.encode(to_),
      "status": status.encode(state),
      "priority": priority.encode(level),
      "updatedAt": JSON.Number(updatedAt),
    },
  ),
  ~decode=json =>
    switch json {
    | JSON.Object(dict{
        "id": JSON.String(id),
        "subject": JSON.String(subject),
        "customer": customerJson,
        "assignee": assigneeJson,
        "status": statusJson,
        "priority": priorityJson,
        "updatedAt": JSON.Number(updatedAt),
      }) =>
      switch (
        person.decode(customerJson),
        assignee.decode(assigneeJson),
        status.decode(statusJson),
        priority.decode(priorityJson),
      ) {
      | (Some(customer), Some(assignee), Some(status), Some(priority)) =>
        Some({id, subject, customer, assignee, status, priority, updatedAt})
      | _ => None
      }
    | _ => None
    },
)

/* A summary and its messages. */
let ticket: Codec.t<t> = Codec.make(
  ~encode=({id, subject, customer, assignee, status, priority, updatedAt, messages: all}) => JSON.Object(
    dict{
      "summary": summary.encode({id, subject, customer, assignee, status, priority, updatedAt}),
      "messages": messages.encode(all),
    },
  ),
  ~decode=json =>
    switch json {
    | JSON.Object(dict{"summary": summaryJson, "messages": messagesJson}) =>
      switch (summary.decode(summaryJson), messages.decode(messagesJson)) {
      | (Some({id, subject, customer, assignee, status, priority, updatedAt}), Some(messages)) =>
        Some({id, subject, customer, assignee, status, priority, updatedAt, messages})
      | _ => None
      }
    | _ => None
    },
)

let assignmentName = assignment =>
  switch assignment {
  | Me => "me"
  | Unassigned => "unassigned"
  }

let assignment = Codec.named(assignmentName, [Me, Unassigned])

let filter: Codec.t<filter> = {
  let status = Codec.option(status)
  let priority = Codec.option(priority)
  let assignment = Codec.option(assignment)
  Codec.make(
    ~encode=({status: state, priority: level, assignment: to_, text}: filter) => JSON.Object(
      dict{
        "status": status.encode(state),
        "priority": priority.encode(level),
        "assignment": assignment.encode(to_),
        "text": JSON.String(text),
      },
    ),
    ~decode=json =>
      switch json {
      | JSON.Object(dict{
          "status": statusJson,
          "priority": priorityJson,
          "assignment": assignmentJson,
          "text": JSON.String(text),
        }) =>
        switch (
          status.decode(statusJson),
          priority.decode(priorityJson),
          assignment.decode(assignmentJson),
        ) {
        | (Some(status), Some(priority), Some(assignment)) =>
          Some({status, priority, assignment, text})
        | _ => None
        }
      | _ => None
      },
  )
}

let actor: Codec.t<actor> = Codec.make(
  ~encode=actor =>
    switch actor {
    | Agent(who) => JSON.Object(dict{"agent": person.encode(who)})
    | Customer(who) => JSON.Object(dict{"customer": person.encode(who)})
    },
  ~decode=json =>
    switch json {
    | JSON.Object(dict{"agent": who}) =>
      person.decode(who)->Option.map((who): actor => Agent(who))
    | JSON.Object(dict{"customer": who}) =>
      person.decode(who)->Option.map((who): actor => Customer(who))
    | _ => None
    },
)

let people: Codec.t<people> = {
  let agents = Codec.array(person)
  Codec.make(
    ~encode=({me, agents: all}: people) => JSON.Object(
      dict{"me": actor.encode(me), "agents": agents.encode(all)},
    ),
    ~decode=json =>
      switch json {
      | JSON.Object(dict{"me": meJson, "agents": agentsJson}) =>
        switch (actor.decode(meJson), agents.decode(agentsJson)) {
        | (Some(me), Some(agents)) => Some({me, agents})
        | _ => None
        }
      | _ => None
      },
  )
}

let action: Codec.t<action> = Codec.make(
  ~encode=action =>
    switch action {
    | OpenNew({subject, text, priority: level}) =>
      JSON.Object(
        dict{
          "type": JSON.String("openNew"),
          "subject": JSON.String(subject),
          "text": JSON.String(text),
          "priority": priority.encode(level),
        },
      )
    | Assign({agentId}) =>
      JSON.Object(dict{"type": JSON.String("assign"), "agentId": JSON.String(agentId)})
    | SetPriority({priority: level}) =>
      JSON.Object(dict{"type": JSON.String("setPriority"), "priority": priority.encode(level)})
    | Reply({text}) => JSON.Object(dict{"type": JSON.String("reply"), "text": JSON.String(text)})
    | Close => JSON.Object(dict{"type": JSON.String("close")})
    },
  ~decode=json =>
    switch json {
    | JSON.Object(dict{
        "type": JSON.String("openNew"),
        "subject": JSON.String(subject),
        "text": JSON.String(text),
        "priority": priorityJson,
      }) =>
      priority.decode(priorityJson)->Option.map(priority => OpenNew({subject, text, priority}))
    | JSON.Object(dict{"type": JSON.String("assign"), "agentId": JSON.String(agentId)}) =>
      Some(Assign({agentId: agentId}))
    | JSON.Object(dict{"type": JSON.String("setPriority"), "priority": priorityJson}) =>
      priority.decode(priorityJson)->Option.map(priority => SetPriority({priority: priority}))
    | JSON.Object(dict{"type": JSON.String("reply"), "text": JSON.String(text)}) =>
      Some(Reply({text: text}))
    | JSON.Object(dict{"type": JSON.String("close")}) => Some(Close)
    | _ => None
    },
)

let command: Codec.t<command> = Codec.make(
  ~encode=({ticketId, action: what}) => JSON.Object(
    dict{"ticketId": JSON.String(ticketId), "action": action.encode(what)},
  ),
  ~decode=json =>
    switch json {
    | JSON.Object(dict{"ticketId": JSON.String(ticketId), "action": actionJson}) =>
      action.decode(actionJson)->Option.map((action): command => {ticketId, action})
    | _ => None
    },
)

let fieldName = field =>
  switch field {
  | Subject => "subject"
  | Text => "text"
  | ReplyText => "replyText"
  }

let field = Codec.named(fieldName, [Subject, Text, ReplyText])

let error: Codec.t<error> = {
  let problems = Codec.array(Codec.tuple2(field, Codec.string))
  Codec.make(
    ~encode=error =>
      switch error {
      | Invalid(messages) => JSON.Object(dict{"invalid": problems.encode(messages)})
      | NoSuchTicket => JSON.String("noSuchTicket")
      | TicketClosed => JSON.String("ticketClosed")
      | AgentsOnly => JSON.String("agentsOnly")
      | UnknownAgent => JSON.String("unknownAgent")
      | AlreadyAssigned => JSON.String("alreadyAssigned")
      | AlreadyThatPriority => JSON.String("alreadyThatPriority")
      | CustomersOnly => JSON.String("customersOnly")
      | BadId => JSON.String("badId")
      | AlreadyExists => JSON.String("alreadyExists")
      },
    ~decode=json =>
      switch json {
      | JSON.Object(dict{"invalid": messages}) =>
        problems.decode(messages)->Option.map((messages): error => Invalid(messages))
      | JSON.String("noSuchTicket") => Some(NoSuchTicket)
      | JSON.String("ticketClosed") => Some(TicketClosed)
      | JSON.String("agentsOnly") => Some(AgentsOnly)
      | JSON.String("unknownAgent") => Some(UnknownAgent)
      | JSON.String("alreadyAssigned") => Some(AlreadyAssigned)
      | JSON.String("alreadyThatPriority") => Some(AlreadyThatPriority)
      | JSON.String("customersOnly") => Some(CustomersOnly)
      | JSON.String("badId") => Some(BadId)
      | JSON.String("alreadyExists") => Some(AlreadyExists)
      | _ => None
      },
  )
}
