/* People and tickets to try the app with. */

module Ticket = Ticketing.Ticket

let password = "demo"
let people: array<(Accounts.User.t, string)> = [
  ({id: "ada", name: "Ada", role: Agent}, "ada@desk.test"),
  ({id: "grace", name: "Grace", role: Agent}, "grace@desk.test"),
  ({id: "carl", name: "Carl", role: Customer}, "carl@example.test"),
  ({id: "dora", name: "Dora", role: Customer}, "dora@example.test"),
]

let at = Date.UTC.makeWithYMDHM(~year=2026, ~month=11, ~day=1, ~hours=9, ~minutes=0)
let carl: Ticket.person = {id: "carl", name: "Carl"}
let dora: Ticket.person = {id: "dora", name: "Dora"}

let ticket = (
  id,
  subject,
  customer,
  text,
  ~hours,
  ~status=Ticket.Open,
  ~priority=Ticket.Normal,
): Ticket.t => {
  let at = at +. hours *. 3_600_000.
  {
    id,
    subject,
    customer,
    assignee: None,
    status,
    priority,
    messages: [{author: customer, at, text}],
    updatedAt: at,
  }
}

let tickets = [
  ticket(
    "t1",
    "Cannot print invoices",
    carl,
    "The print button does nothing.",
    ~hours=1.,
    ~priority=High,
  ),
  ticket("t2", "Wrong address on my order", dora, "Please change it to 5 Hill Road.", ~hours=2.),
  ticket("t3", "Password reset mail is late", carl, "It took an hour to arrive.", ~hours=3.),
  ticket("t4", "Thanks!", dora, "All good now.", ~hours=0., ~status=Closed, ~priority=Low),
]

/* Once there is an agent it does nothing, and it never replaces what is there. */
let fill = async (
  ~accounts: AccountsServer.AccountsStore.t,
  ~tickets as store: TicketingServer.TicketStore.t,
) => {
  if (await accounts.agents()) == [] {
    let passwordHash = LiveServer.Password.hash(password)
    for i in 0 to Array.length(people) - 1 {
      let (user, email) = people->Array.getUnsafe(i)
      if (await accounts.user(user.id)) == None {
        await accounts.addAccount({user, email, passwordHash})
      }
    }
    for i in 0 to Array.length(tickets) - 1 {
      let ticket = tickets->Array.getUnsafe(i)
      let _ = await store.update(ticket.id, current => Ok(current->Option.getOr(ticket)))
    }
    Console.log(
      `Added what there was not of the example data. Sign in with the password "${password}" as:`,
    )
    people->Array.forEach((({role}, email)) =>
      Console.log(`  ${email}  ${Accounts.User.roleName(role)}`)
    )
  }
}
