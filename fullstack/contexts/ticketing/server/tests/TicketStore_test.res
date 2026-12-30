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
      messages: [...t1.messages, {author: ada, at: 3., text: "Done"}],
      updatedAt: 3.,
    }
    equal(await store.update("t1", _ => Ok(changed)), Ok(changed))
    equal(await store.find("t1"), Some(changed))
  })
  testAsync(adapter ++ " hands the rule the stored ticket and keeps it after an error", async () => {
    let store = await filled(make)
    let seen = ref(None)
    let refused = await store.update("t1", current => {
      seen := current
      Error(TicketClosed)
    })
    equal(refused, Error(TicketClosed))
    equal(seen.contents, Some(t1))
    equal(await store.find("t1"), Some(t1))
  })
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
    let list = (visibleTo, status) => store.list(~visibleTo, {status: status})
    equal(ids(await list(Agent(ada), None)), ["t3", "t2", "t1"])
    equal(ids(await list(Agent(ada), Some(Open))), ["t2", "t1"])
    equal(ids(await list(Customer(carl), None)), ["t3", "t1"])
    equal(ids(await list(Customer(carl), Some(Closed))), ["t3"])
  })
}

contract("memory", TicketStore.memory)
contract("sqlite", () => TicketStore.sqlite(KitServer.Sqlite.open_(":memory:")))
