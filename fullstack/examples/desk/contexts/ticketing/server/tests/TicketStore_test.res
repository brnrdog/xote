/* Both adapters must behave the same. */

open Testing.Test
open Ticketing.Ticket

let ada = {id: "ada", name: "Ada"}
let carl = {id: "carl", name: "Carl"}
let dora = {id: "dora", name: "Dora"}
let ticket = (id, customer, updatedAt): t => {
  id,
  subject: `About ${id}`,
  customer,
  assignee: None,
  status: Open,
  priority: High,
  messages: [{author: customer, at: updatedAt, text: "Hello"}],
  updatedAt,
}
let t1 = ticket("t1", carl, 1.)
let t2 = ticket("t2", dora, 2.)

let filled = async (make: unit => TicketStore.t) => {
  let store = make()
  let _ = await store.update("t1", _ => Ok(t1))
  let _ = await store.update("t2", _ => Ok(t2))
  store
}
let ids = tickets => tickets->Array.map((ticket: summary) => ticket.id)

let contract = (adapter, make) => {
  testAsync(adapter ++ " gives back what was stored", async () => {
    let store = await filled(make)
    equal(await store.find("t1"), Some(t1))
    equal(await store.find("none"), None)
    let changed = {
      ...t1,
      assignee: Some(ada),
      status: Closed,
      priority: Low,
      messages: [...t1.messages, {author: ada, at: 3., text: "Done"}],
      updatedAt: 3.,
    }
    equal(await store.update("t1", _ => Ok(changed)), Ok(changed))
    equal(await store.find("t1"), Some(changed))
  })
  testAsync(
    adapter ++ " hands the rule the stored ticket and keeps it after an error",
    async () => {
      let store = await filled(make)
      let seen = ref(None)
      let refused = await store.update("t1", current => {
        seen := current
        Error(TicketClosed)
      })
      equal(refused, Error(TicketClosed))
      equal(seen.contents, Some(t1))
      equal(await store.find("t1"), Some(t1))
    },
  )
  testAsync(adapter ++ " stores nothing when the rule throws, and goes on working", async () => {
    let store = await filled(make)
    let threw = switch await store.update("t1", _ => JsError.throwWithMessage("bug")) {
    | _ => false
    | exception _ => true
    }
    equal(threw, true)
    equal(await store.update("t2", _ => Ok(t2)), Ok(t2))
  })
  testAsync(adapter ++ " lists what a person may see, last changed first", async () => {
    let store = await filled(make)
    let _ = await store.update("t3", _ => Ok({...ticket("t3", carl, 3.), status: Closed}))
    let list = (visibleTo, status) => store.list(~visibleTo, {...everything, status})
    equal(ids(await list(Agent(ada), None)), ["t3", "t2", "t1"])
    equal(ids(await list(Agent(ada), Some(Open))), ["t2", "t1"])
    equal(ids(await list(Customer(carl), None)), ["t3", "t1"])
    equal(ids(await list(Customer(carl), Some(Closed))), ["t3"])
  })
  testAsync(adapter ++ " lists what `Ticket.matches` matches, for every filter", async () => {
    let store = await filled(make)
    let stored = [
      t1,
      t2,
      {...ticket("t3", carl, 3.), assignee: Some(ada), priority: Low},
      {...ticket("t4", carl, 4.), assignee: Some(dora), status: Closed, priority: Normal},
      {...ticket("t5", dora, 5.), subject: "ÄRGER 100%", status: Closed},
    ]
    for i in 0 to Array.length(stored) - 1 {
      let ticket = stored->Array.getUnsafe(i)
      let _ = await store.update(ticket.id, _ => Ok(ticket))
    }
    let expected = (by, filter) =>
      stored
      ->Array.filter(ticket => canSee(ticket, by) && summary(ticket)->matches(filter, ~by))
      ->Array.map(ticket => ticket.id)
      ->Array.toReversed
    let filters =
      [None, Some(Open), Some(Closed)]->Array.flatMap(status =>
        [None, ...priorities->Array.map(priority => Some(priority))]->Array.flatMap(
          priority =>
            [None, Some(Me), Some(Unassigned)]->Array.flatMap(
              assignment =>
                ["", "about", "ärger", "%", "_", "'"]->Array.map(
                  text => {status, priority, assignment, text},
                ),
            ),
        )
      )
    for i in 0 to Array.length(filters) - 1 {
      let filter = filters->Array.getUnsafe(i)
      equal(ids(await store.list(~visibleTo=Agent(ada), filter)), expected(Agent(ada), filter))
      equal(
        ids(await store.list(~visibleTo=Customer(carl), filter)),
        expected(Customer(carl), filter),
      )
    }
  })
}

contract("memory", TicketStore.memory)
contract("sqlite", () => TicketStore.sqlite(LiveServer.Sqlite.open_(":memory:")))

testAsync(
  "a ticket stored before there were priorities has a normal one, which can change",
  async () => {
    open LiveServer
    let db = Sqlite.open_(":memory:")
    db->Sqlite.migrate(~context="ticketing", TicketStore.migrations->Array.slice(~start=0, ~end=1))
    db->Sqlite.write(
      `INSERT INTO tickets (id, subject, customer_id, customer_name, status, updated_at)
     VALUES ('t1', 'About t1', 'carl', 'Carl', 'open', 1)`,
      [],
    )
    db->Sqlite.write("INSERT INTO messages VALUES ('t1', 0, 'carl', 'Carl', 1, 'Hello')", [])
    let store = TicketStore.sqlite(db)
    equal(await store.find("t1"), Some({...t1, priority: Normal}))
    equal(
      ids(await store.list(~visibleTo=Agent(ada), {...everything, priority: Some(Normal)})),
      ["t1"],
    )
    let _ = await store.update("t1", _ => Ok(t1))
    /* The next start of the server finds nothing left to migrate. */
    equal(await TicketStore.sqlite(db).find("t1"), Some(t1))
  },
)
