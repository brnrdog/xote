/* Both stores must behave the same. */

open Testing.Test

@new external request: (string, {"headers": dict<string>}) => Web.Request.t = "Request"

let contract = (kind, make: unit => Session.store) => {
  let started = async (~from="https://app.test/sign-in", ~cookie="") => {
    let store = make()
    let users = Map.fromArray([("ada", "Ada")])
    let session = Session.make(~store, ~user=async id => users->Map.get(id), ~rights=_ => "")
    let response = await store->Session.signIn(
      request(from, {"headers": dict{"cookie": cookie}}),
      ~userId="ada",
      ~next="/notes",
    )
    let cookie = response.headers->Web.Headers.get("set-cookie")->Option.getOrThrow
    let viewer = async cookie =>
      (await session(request("https://app.test/", {"headers": dict{"cookie": cookie}})))
      ->Option.map(({user}) => user)
    (store, users, cookie, viewer, response)
  }
  let pair = cookie => cookie->String.split(";")->Array.getUnsafe(0)

  testAsync(kind ++ " knows a person by their cookie, until they sign out", async () => {
    let (store, _, cookie, viewer, response) = await started()
    equal(response.headers->Web.Headers.get("location"), Some("/notes"))
    equal(await viewer(pair(cookie)), Some("Ada"))
    equal(await viewer(""), None)
    equal(await viewer("session=other"), None)
    let headers = {"headers": dict{"cookie": pair(cookie)}}
    let out = await store->Session.signOut(
      request("https://app.test/", headers),
      ~next="//evil.test",
    )
    equal(out.headers->Web.Headers.get("location"), Some("/"))
    /* The browser drops the cookie at once. */
    let gone = out.headers->Web.Headers.get("set-cookie")->Option.getOr("")
    equal(gone, "session=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0; Secure")
    equal(await viewer(pair(cookie)), None)
  })

  testAsync(kind ++ " signs in with a new token each time, for seven days", async () => {
    let added = []
    let store = make()
    let store = {
      ...store,
      add: (entry, ~now) => {
        added->Array.push((entry, now))
        store.add(entry, ~now)
      },
    }
    let signIn = async next => {
      let response = await store->Session.signIn(
        request("https://app.test/sign-in", {"headers": dict{}}),
        ~userId="ada",
        ~next,
      )
      let cookie = pair(response.headers->Web.Headers.get("set-cookie")->Option.getOrThrow)
      (cookie, response.headers->Web.Headers.get("location"))
    }
    let (first, location) = await signIn("//evil.test")
    equal(location, Some("/"))
    let (second, _) = await signIn("/")
    equal(first == second, false)
    /* Two random UUIDs. */
    equal(/^session=([0-9a-f]{8}(-[0-9a-f]{4}){3}-[0-9a-f]{12}){2}$/->RegExp.test(first), true)
    added->Array.forEach((({expiresAt}, now)) => equal(expiresAt -. now, 604_800_000.))
  })

  testAsync(kind ++ " has another key for another person, whatever their rights", async () => {
    let store = make()
    let session = Session.make(~store, ~user=async id => Some(id), ~rights=_ => "agent")
    let keyOf = async userId => {
      await store.add(
        {tokenHash: Hash.sha256(userId), userId, expiresAt: Date.now() +. 60000.},
        ~now=0.,
      )
      (await session(request("https://app.test/", {"headers": dict{"cookie": "session=" ++ userId}})))
      ->Option.map(({key}) => key)
    }
    equal(await keyOf("ada"), Some(`["ada","agent"]`))
    equal(await keyOf("eve"), Some(`["eve","agent"]`))
  })

  testAsync(kind ++ " forgets a person whose account is gone", async () => {
    let (_, users, cookie, viewer, _) = await started()
    users->Map.delete("ada")->ignore
    equal(await viewer(pair(cookie)), None)
  })

  testAsync(kind ++ " keeps entries until they expire or are removed", async () => {
    let store = make()
    let entry = (tokenHash, expiresAt): Session.entry => {tokenHash, userId: "ada", expiresAt}
    await store.add(entry("a", 5.), ~now=0.)
    await store.add(entry("b", 20.), ~now=0.)
    equal(await store.find("a"), Some(entry("a", 5.)))
    /* A new session clears away the expired ones. */
    await store.add(entry("c", 20.), ~now=5.)
    equal(await store.find("a"), None)
    await store.remove("b")
    equal(await store.find("b"), None)
    equal(await store.find("c"), Some(entry("c", 20.)))
  })

  testAsync(kind ++ " does not accept an expired session", async () => {
    let store = make()
    let session = Session.make(~store, ~user=async id => Some(id), ~rights=_ => "")
    let tokenHash = Hash.sha256("t")
    let asking = request("https://app.test/", {"headers": dict{"cookie": "session=t"}})
    await store.add({tokenHash, userId: "ada", expiresAt: Date.now() +. 60000.}, ~now=0.)
    equal(await session(asking), Some({user: "ada", key: `["ada",""]`}))
    await store.remove(tokenHash)
    await store.add({tokenHash, userId: "ada", expiresAt: Date.now() -. 1.}, ~now=0.)
    equal(await session(asking), None)
  })

  testAsync(kind ++ " sends the cookie over TLS only, except on this machine", async () => {
    let cookieFrom = async from => {
      let (_, _, cookie, _, _) = await started(~from)
      cookie->String.replaceRegExp(/session=[\w-]+/, "session=…")
    }
    let always = "session=…; Path=/; HttpOnly; SameSite=Lax; Max-Age=604800"
    /* A proxy ends the TLS, so the server itself sees http. */
    equal(await cookieFrom("http://app.test/sign-in"), always ++ "; Secure")
    equal(await cookieFrom("http://localhost.evil.test/sign-in"), always ++ "; Secure")
    equal(await cookieFrom("http://localhost:3000/sign-in"), always)
    equal(await cookieFrom("http://127.0.0.1:3000/sign-in"), always)
    equal(await cookieFrom("http://[::1]:3000/sign-in"), always)
  })
}

contract("memory", Session.memory)
contract("sqlite", () => Session.sqlite(Sqlite.open_(":memory:")))
