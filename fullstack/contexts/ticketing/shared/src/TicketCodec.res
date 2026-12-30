/* How tickets and commands travel. `decode` must know every case `encode` does:
   `TicketCodec_test` checks it with one value of each. */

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

let statusOfName = (name): option<status> =>
  switch name {
  | "open" => Some(Open)
  | "closed" => Some(Closed)
  | _ => None
  }

let status = Codec.make(
  ~encode=(status: status) => JSON.String(statusName(status)),
  ~decode=json =>
    switch json {
    | JSON.String(name) => statusOfName(name)
    | _ => None
    },
)

let message: Codec.t<message> = Codec.make(
  ~encode=message => JSON.Object(
    dict{
      "author": person.encode(message.author),
      "at": JSON.Number(message.at),
      "text": JSON.String(message.text),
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
  ~encode=ticket => JSON.Object(
    dict{
      "id": JSON.String(ticket.id),
      "subject": JSON.String(ticket.subject),
      "customer": person.encode(ticket.customer),
      "assignee": assignee.encode(ticket.assignee),
      "status": status.encode(ticket.status),
      "updatedAt": JSON.Number(ticket.updatedAt),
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
        "updatedAt": JSON.Number(updatedAt),
      }) =>
      switch (
        person.decode(customerJson),
        assignee.decode(assigneeJson),
        status.decode(statusJson),
      ) {
      | (Some(customer), Some(assignee), Some(status)) =>
        Some({id, subject, customer, assignee, status, updatedAt})
      | _ => None
      }
    | _ => None
    },
)

/* A summary and its messages. */
let ticket: Codec.t<t> = Codec.make(
  ~encode=ticket => JSON.Object(
    dict{
      "summary": summary.encode(Ticket.summary(ticket)),
      "messages": messages.encode(ticket.messages),
    },
  ),
  ~decode=json =>
    switch json {
    | JSON.Object(dict{"summary": summaryJson, "messages": messagesJson}) =>
      switch (summary.decode(summaryJson), messages.decode(messagesJson)) {
      | (Some({id, subject, customer, assignee, status, updatedAt}), Some(messages)) =>
        Some({id, subject, customer, assignee, status, updatedAt, messages})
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

let assignmentOfName = name =>
  switch name {
  | "me" => Some(Me)
  | "unassigned" => Some(Unassigned)
  | _ => None
  }

let assignment = Codec.make(
  ~encode=assignment => JSON.String(assignmentName(assignment)),
  ~decode=json =>
    switch json {
    | JSON.String(name) => assignmentOfName(name)
    | _ => None
    },
)

let filter: Codec.t<filter> = {
  let status = Codec.option(status)
  let assignment = Codec.option(assignment)
  Codec.make(
    ~encode=(filter: filter) => JSON.Object(
      dict{
        "status": status.encode(filter.status),
        "assignment": assignment.encode(filter.assignment),
        "text": JSON.String(filter.text),
      },
    ),
    ~decode=json =>
      switch json {
      | JSON.Object(dict{
          "status": statusJson,
          "assignment": assignmentJson,
          "text": JSON.String(text),
        }) =>
        switch (status.decode(statusJson), assignment.decode(assignmentJson)) {
        | (Some(status), Some(assignment)) => Some({status, assignment, text})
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

let desk: Codec.t<desk> = {
  let agents = Codec.array(person)
  Codec.make(
    ~encode=(desk: desk) => JSON.Object(
      dict{"me": actor.encode(desk.me), "agents": agents.encode(desk.agents)},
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
    | OpenNew({subject, text}) =>
      JSON.Object(
        dict{
          "type": JSON.String("openNew"),
          "subject": JSON.String(subject),
          "text": JSON.String(text),
        },
      )
    | Assign({agentId}) =>
      JSON.Object(dict{"type": JSON.String("assign"), "agentId": JSON.String(agentId)})
    | Reply({text}) => JSON.Object(dict{"type": JSON.String("reply"), "text": JSON.String(text)})
    | Close => JSON.Object(dict{"type": JSON.String("close")})
    },
  ~decode=json =>
    switch json {
    | JSON.Object(dict{
        "type": JSON.String("openNew"),
        "subject": JSON.String(subject),
        "text": JSON.String(text),
      }) =>
      Some(OpenNew({subject, text}))
    | JSON.Object(dict{"type": JSON.String("assign"), "agentId": JSON.String(agentId)}) =>
      Some(Assign({agentId: agentId}))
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

let field: Codec.t<field> = Codec.make(
  ~encode=field =>
    switch field {
    | Subject => JSON.String("subject")
    | Text => JSON.String("text")
    | ReplyText => JSON.String("replyText")
    },
  ~decode=json =>
    switch json {
    | JSON.String("subject") => Some(Subject)
    | JSON.String("text") => Some(Text)
    | JSON.String("replyText") => Some(ReplyText)
    | _ => None
    },
)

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
      | JSON.String("customersOnly") => Some(CustomersOnly)
      | JSON.String("badId") => Some(BadId)
      | JSON.String("alreadyExists") => Some(AlreadyExists)
      | _ => None
      },
  )
}
