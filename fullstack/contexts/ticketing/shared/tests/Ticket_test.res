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
  messages: [{author: carl, at: 1., text: "It is on fire."}],
  updatedAt: 1.,
}
let closed = {...ticket, status: Closed}

let decide = (current, action, by) =>
  decide(current, {ticketId: "t1", action}, {by, at: 2., agents: [ada, grace]})
let assignToGrace = Assign({agentId: "grace"})

test("an agent assigns a ticket to any agent", () =>
  equal(
    decide(Some(ticket), assignToGrace, Agent(ada)),
    Ok({...ticket, assignee: Some(grace), updatedAt: 2.}),
  )
)
test("a closed ticket cannot be assigned, replied to or closed", () =>
  [assignToGrace, Reply({text: "Hello"}), Close]->Array.forEach(action =>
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
  [assignToGrace, Reply({text: ""}), Close]->Array.forEach(action => {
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
  equal(replyProblems("a"->String.repeat(maxReplyLength + 1))->Array.length, 1)
  equal(replyProblems("a"->String.repeat(maxReplyLength)), [])
  equal(
    decide(Some(ticket), Reply({text: ""}), Agent(ada)),
    Error(Invalid([(ReplyText, "Write a reply first.")])),
  )
})
test("agents see every ticket, customers their own", () => {
  equal(canSee(ticket, Agent(ada)), true)
  equal(canSee(ticket, Customer(carl)), true)
  equal(canSee(ticket, Customer(dora)), false)
})
