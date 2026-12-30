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
  })
  testAsync(adapter ++ " keeps a session until it expires or is removed", async () => {
    let store = await filled()
    await store.addSession({tokenHash: "h", userId: "carl", expiresAt: 10.})
    equal(await store.userOfSession("h", ~now=9.), Some(carl.user))
    equal(await store.userOfSession("h", ~now=10.), None)
    equal(await store.userOfSession("other", ~now=9.), None)
    await store.removeSession("h")
    equal(await store.userOfSession("h", ~now=9.), None)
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
test("only a path of this site is followed after signing in", () => {
  equal(Service.ownPath("/tickets?status=open"), "/tickets?status=open")
  ["//evil.test", "https://evil.test", "/\\evil.test", "", "javascript:alert(1)", "@evil.test/"]->Array.forEach(
    next => equal(Service.ownPath(next), "/"),
  )
})
