open Testing.Test
open Ticket

let ada = {id: "ada", name: "Ada"}
let grace = {id: "grace", name: "Grace"}
let carl = {id: "carl", name: "Carl"}
let dora = {id: "dora", name: "Dora"}

let ticket: t = {
  id: "t1",
  subject: "Printer",
  customer: carl,
  assignee: None,
  status: Open,
  priority: Normal,
  messages: [{author: carl, at: 1., text: "It is on fire."}],
  updatedAt: 1.,
}
let closed = {...ticket, status: Closed}

let decide = (current, action, by) =>
  decide(current, {ticketId: "t1", action}, {by, at: 2., agents: [ada, grace]})
let assignToGrace = Assign({agentId: "grace"})
let raise = SetPriority({priority: High})

test("an agent assigns a ticket to any agent", () =>
  equal(
    decide(Some(ticket), assignToGrace, Agent(ada)),
    Ok({...ticket, assignee: Some(grace), updatedAt: 2.}),
  )
)
test("an agent sets any priority but the one it has", () => {
  priorities->Array.forEach(from =>
    priorities->Array.forEach(priority =>
      equal(
        decide(Some({...ticket, priority: from}), SetPriority({priority: priority}), Agent(ada)),
        from == priority ? Error(AlreadyThatPriority) : Ok({...ticket, priority, updatedAt: 2.}),
      )
    )
  )
})
test("every priority can be chosen", () => {
  /* The compiler refuses this without a case for a new one, which then belongs in
     `priorities` and in the list below too. */
  let place = priority =>
    switch priority {
    | Low => 0
    | Normal => 1
    | High => 2
    }
  equal(priorities->Array.map(place), [0, 1, 2])
})
test("a closed ticket cannot be assigned, given a priority, replied to or closed", () =>
  [assignToGrace, raise, Reply({text: "Hello"}), Close]->Array.forEach(action =>
    equal(decide(Some(closed), action, Agent(ada)), Error(TicketClosed))
  )
)
test("a customer cannot assign, not even their own ticket", () =>
  equal(decide(Some(ticket), assignToGrace, Customer(carl)), Error(AgentsOnly))
)
test("a ticket is assigned to agents only", () =>
  equal(decide(Some(ticket), Assign({agentId: "carl"}), Agent(ada)), Error(UnknownAgent))
)
test("assigning twice is refused", () => {
  let assigned = {...ticket, assignee: Some(grace)}
  equal(decide(Some(assigned), assignToGrace, Agent(ada)), Error(AlreadyAssigned))
})
test("nobody learns that somebody else's ticket exists", () =>
  [assignToGrace, raise, Reply({text: ""}), Close]->Array.forEach(action => {
    equal(decide(None, action, Customer(dora)), Error(NoSuchTicket))
    equal(decide(Some(ticket), action, Customer(dora)), Error(NoSuchTicket))
    equal(decide(Some(closed), action, Customer(dora)), Error(NoSuchTicket))
  })
)
test("a customer replies to their own ticket, and the text is trimmed", () =>
  equal(
    decide(Some(ticket), Reply({text: " Still on fire. "}), Customer(carl)),
    Ok({
      ...ticket,
      messages: [...ticket.messages, {author: carl, at: 2., text: "Still on fire."}],
      updatedAt: 2.,
    }),
  )
)
test("an empty or a huge reply is refused", () => {
  equal(replyProblems("  ")->Array.length, 1)
  equal(replyProblems("a"->String.repeat(maxTextLength + 1))->Array.length, 1)
  equal(replyProblems("a"->String.repeat(maxTextLength)), [])
  equal(
    decide(Some(ticket), Reply({text: ""}), Agent(ada)),
    Error(Invalid([(ReplyText, "Write a reply first.")])),
  )
})
test("a text that storage would cut short is refused", () =>
  equal(replyProblems("before\u0000after")->Array.length, 1)
)
test("agents see every ticket, customers their own", () => {
  equal(canSee(ticket, Agent(ada)), true)
  equal(canSee(ticket, Customer(carl)), true)
  equal(canSee(ticket, Customer(dora)), false)
})

/* Every command, by everyone, in every state. A line that is missing here is a
   rule nobody decided on. */
let newId = "0123456789abcdef0123456789abcdef"
let draft = {subject: "Printer", text: "It is on fire.", priority: Normal}
let assigned = {...ticket, assignee: Some(grace)}
let agent = Agent(ada)
let owner = Customer(carl)
let stranger = Customer(dora)
let word = decided =>
  switch decided {
  | Ok(_) => "ok"
  | Error(Invalid(_)) => "invalid"
  | Error(NoSuchTicket) => "no such ticket"
  | Error(TicketClosed) => "closed"
  | Error(AgentsOnly) => "agents only"
  | Error(CustomersOnly) => "customers only"
  | Error(UnknownAgent) => "unknown agent"
  | Error(AlreadyAssigned) => "already assigned"
  | Error(AlreadyThatPriority) => "already that priority"
  | Error(AlreadyExists) => "already exists"
  | Error(BadId) => "bad id"
  }
test("who may do what, and when", () => {
  let states = [None, Some(ticket), Some(assigned), Some(closed)]
  let row = (action, by) =>
    states->Array.map(current =>
      word(Ticket.decide(current, {ticketId: newId, action}, {by, at: 2., agents: [ada, grace]}))
    )
  let none = "no such ticket"
  /*                                    none     open           assigned            closed */
  equal(row(OpenNew(draft), agent), ["customers only", "customers only", "customers only", "customers only"])
  equal(row(OpenNew(draft), owner), ["ok", "ok", "ok", "ok"])
  equal(row(OpenNew(draft), stranger), ["ok", none, none, none])
  equal(row(assignToGrace, agent), [none, "ok", "already assigned", "closed"])
  equal(row(assignToGrace, owner), [none, "agents only", "agents only", "closed"])
  equal(row(assignToGrace, stranger), [none, none, none, none])
  equal(row(raise, agent), [none, "ok", "ok", "closed"])
  equal(row(raise, owner), [none, "agents only", "agents only", "closed"])
  equal(row(raise, stranger), [none, none, none, none])
  equal(row(SetPriority({priority: Normal}), agent), [none, "already that priority", "already that priority", "closed"])
  equal(row(Reply({text: "Hi"}), agent), [none, "ok", "ok", "closed"])
  equal(row(Reply({text: "Hi"}), owner), [none, "ok", "ok", "closed"])
  equal(row(Reply({text: "Hi"}), stranger), [none, none, none, none])
  equal(row(Close, agent), [none, "ok", "ok", "closed"])
  equal(row(Close, owner), [none, "ok", "ok", "closed"])
  equal(row(Close, stranger), [none, none, none, none])
})

let openAs = (~id=newId, ~current=None, draft) =>
  Ticket.decide(current, {ticketId: id, action: OpenNew(draft)}, {by: owner, at: 1., agents: []})
test("a customer opens a ticket of their own, with the priority they chose", () =>
  priorities->Array.forEach(priority =>
    equal(
      openAs({subject: " Printer ", text: "It is on fire.\n", priority}),
      Ok({...ticket, id: newId, priority}),
    )
  )
)
test("opening the same ticket twice changes nothing, and another text is refused", () => {
  equal(openAs(~current=Some(assigned), draft), Ok(assigned))
  /* An agent changed the priority before the command came again. */
  let raised = {...ticket, priority: High}
  equal(openAs(~current=Some(raised), draft), Ok(raised))
  equal(openAs(~current=Some(ticket), {...draft, text: "Other"}), Error(AlreadyExists))
})
test("a new ticket needs both texts, and an id like the ones we make", () => {
  equal(
    openAs({...draft, subject: " ", text: ""}),
    Error(Invalid([(Subject, "Give it a subject."), (Text, "Describe the problem.")])),
  )
  equal(word(openAs({...draft, subject: "a"->String.repeat(maxSubjectLength + 1)})), "invalid")
  equal(word(openAs({...draft, subject: "a"->String.repeat(maxSubjectLength)})), "ok")
  equal(openAs(~id="../t1", draft), Error(BadId))
  /* The same for a ticket that exists, or the answer would tell. */
  equal(openAs(~id="t2", ~current=Some({...ticket, customer: dora}), draft), Error(BadId))
})
test("a filter's parts all have to match", () => {
  let mine = {...summary(ticket), assignee: Some(ada)}
  let shown = filter => mine->matches(filter, ~by=agent)
  equal(shown(everything), true)
  equal(shown({status: Some(Open), priority: Some(Normal), assignment: Some(Me), text: " PRINT "}), true)
  equal(shown({...everything, status: Some(Closed)}), false)
  equal(shown({...everything, priority: Some(High)}), false)
  equal(shown({...everything, assignment: Some(Unassigned)}), false)
  equal(shown({...everything, text: "scanner"}), false)
  equal(mine->matches({...everything, assignment: Some(Me)}, ~by=Agent(grace)), false)
  equal(summary(ticket)->matches({...everything, assignment: Some(Unassigned)}, ~by=agent), true)
})
