/* One value for every case. The compiler does not check `decode` for you. */

open Testing.Test
open Ticket

let ada = {id: "ada", name: "Ada"}
let ticket: t = {
  id: "t1",
  subject: "</SCRIPT> \"quoted\"",
  customer: {id: "carl", name: "Carl"},
  assignee: Some(ada),
  status: Closed,
  priority: High,
  messages: [{author: ada, at: 1.5, text: "Two\nlines"}],
  updatedAt: 2.,
}
let check = (name, codec: Live.Codec.t<'a>, values) =>
  test(name ++ " survives the trip", () =>
    roundTrip(~encode=codec.encode, ~decode=codec.decode, values)
  )

check(
  "ticket",
  TicketCodec.ticket,
  [ticket, {...ticket, assignee: None, status: Open, priority: Normal}, {...ticket, priority: Low}],
)
check("summary", TicketCodec.summary, [summary(ticket)])
check(
  "filter",
  TicketCodec.filter,
  [
    everything,
    {status: Some(Open), priority: Some(Low), assignment: Some(Me), text: "a"},
    {status: Some(Closed), priority: Some(High), assignment: Some(Unassigned), text: ""},
  ],
)
check(
  "people",
  TicketCodec.people,
  [{me: Agent(ada), agents: [ada]}, {me: Customer(ada), agents: []}],
)
check(
  "command",
  TicketCodec.command,
  [
    OpenNew({subject: "A", text: "B", priority: High}),
    Assign({agentId: "ada"}),
    SetPriority({priority: Low}),
    Reply({text: "Hi"}),
    Close,
  ]->Array.map(action => {ticketId: "t1", action}),
)
check(
  "error",
  TicketCodec.error,
  [
    Invalid([(Subject, "a"), (Text, "b"), (ReplyText, "c")]),
    NoSuchTicket,
    TicketClosed,
    AgentsOnly,
    UnknownAgent,
    AlreadyAssigned,
    AlreadyThatPriority,
    CustomersOnly,
    BadId,
    AlreadyExists,
  ],
)
test("an address and its filter agree", () =>
  [
    everything,
    {status: Some(Open), priority: Some(High), assignment: Some(Unassigned), text: "50% & more?"},
    {...everything, assignment: Some(Me)},
  ]->Array.forEach(filter => {
    let search = TicketUrl.search(filter)
    equal(TicketUrl.filterOf({pathname: "/tickets", search, hash: ""}), filter)
  })
)
test("a screen's needs are a value", () =>
  equal(
    TicketDetail.screen("t1").questions,
    [{query: "ticketing.ticket", input: String("t1")}, {query: "ticketing.people", input: Null}],
  )
)
