/* Both adapters must behave the same. */

open Testing.Test
open AccountsStore

let ada: account = {
  user: {id: "ada", name: "Ada", role: Agent},
  email: "ada@desk.test",
  passwordHash: "x",
}
let carl: account = {
  user: {id: "carl", name: "Carl", role: Customer},
  email: "carl@example.test",
  passwordHash: "y",
}

let contract = (adapter, make: unit => AccountsStore.t) => {
  let filled = async () => {
    let store = make()
    await store.addAccount(ada)
    await store.addAccount(carl)
    store
  }
  testAsync(adapter ++ " finds accounts and agents", async () => {
    let store = await filled()
    equal(await store.accountByEmail("ada@desk.test"), Some(ada))
    equal(await store.accountByEmail("nobody"), None)
    equal(await store.agents(), [ada.user])
    equal(await store.user("carl"), Some(carl.user))
    equal(await store.user("nobody"), None)
  })
}

contract("memory", AccountsStore.memory)
contract("sqlite", () => AccountsStore.sqlite(KitServer.Sqlite.open_(":memory:")))

test("a password matches its own hash only", () => {
  let hash = Password.hash("demo")
  equal(Password.matches("demo", hash), true)
  equal(Password.matches("Demo", hash), false)
  equal(Password.hash("demo") == hash, false)
})
