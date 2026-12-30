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
  messages: [{author: ada, at: 1.5, text: "Two\nlines"}],
  updatedAt: 2.,
}
let check = (name, codec: Kit.Codec.t<'a>, values) =>
  test(name ++ " survives the trip", () =>
    roundTrip(~encode=codec.encode, ~decode=codec.decode, values)
  )

check("ticket", TicketCodec.ticket, [ticket, {...ticket, assignee: None, status: Open}])
check("summary", TicketCodec.summary, [summary(ticket)])
check("filter", TicketCodec.filter, [{status: None}, {status: Some(Open)}, {status: Some(Closed)}])
check("desk", TicketCodec.desk, [{me: Agent(ada), agents: [ada]}, {me: Customer(ada), agents: []}])
check(
  "command",
  TicketCodec.command,
  [Assign({agentId: "ada"}), Reply({text: "Hi"}), Close]->Array.map(action => {ticketId: "t1", action}),
)
check(
  "error",
  TicketCodec.error,
  [
    Invalid([(ReplyText, "Write a reply first.")]),
    NoSuchTicket,
    TicketClosed,
    AgentsOnly,
    UnknownAgent,
    AlreadyAssigned,
  ],
)
test("an address and its filter agree", () =>
  [{status: None}, {status: Some(Open)}]->Array.forEach(filter => {
    let search = TicketUrl.list(filter)->String.replace("/tickets", "")
    equal(TicketUrl.filterOf({pathname: "/tickets", search, hash: ""}), filter)
  })
)
test("a screen's needs are a value", () =>
  equal(
    TicketDetail.screen("t1").questions,
    [{query: "ticketing.ticket", input: String("t1")}, {query: "ticketing.desk", input: Null}],
  )
)
