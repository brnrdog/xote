/***
Who is asking. `make` keeps people signed in with a cookie. An app that knows
them some other way, such as a header from a proxy, writes the record itself.
*/

/** `key` says who it is and what they may do. A page that was made for another
    key reloads, and what it sends is not carried out. */
type viewer<'user> = {user: 'user, key: string}

/** Called for every request and for every message of a stream. */
type t<'user> = Web.Request.t => promise<option<viewer<'user>>>

/** For an app without sign-in: everybody is the same user, `()`. */
let none: t<unit> = async _ => Some({user: (), key: ""})

/** Only the hash of a token is stored, so a stolen database signs nobody in. */
type entry = {tokenHash: string, userId: string, expiresAt: float}

/** Where the sessions are. `memory` and `sqlite` are here. */
type store = {
  /** Also forgets those that have expired. */
  add: (entry, ~now: float) => promise<unit>,
  find: string => promise<option<entry>>,
  remove: string => promise<unit>,
}

let memory = (): store => {
  let entries: Map.t<string, entry> = Map.make()
  {
    add: async (entry, ~now) => {
      entries->Map.forEach(({tokenHash, expiresAt}) =>
        if expiresAt <= now {
          entries->Map.delete(tokenHash)->ignore
        }
      )
      entries->Map.set(entry.tokenHash, entry)
    },
    find: async tokenHash => entries->Map.get(tokenHash),
    remove: async tokenHash => entries->Map.delete(tokenHash)->ignore,
  }
}

/* "kit" is what Xote Live was called first. Databases that exist know these names:
 with another one, the table would be made again, and the app would not start. */
let migrations = [
  `CREATE TABLE kit_sessions (token_hash TEXT PRIMARY KEY, user_id TEXT NOT NULL, expires_at REAL NOT NULL)`,
]

let sqlite = (db): store => {
  db->Sqlite.migrate(~context="kit.sessions", migrations)
  {
    add: async ({tokenHash, userId, expiresAt}, ~now) => {
      db->Sqlite.write("DELETE FROM kit_sessions WHERE expires_at <= ?", [Number(now)])
      db->Sqlite.write(
        "INSERT INTO kit_sessions (token_hash, user_id, expires_at) VALUES (?, ?, ?)",
        [String(tokenHash), String(userId), Number(expiresAt)],
      )
    },
    find: async tokenHash =>
      switch db->Sqlite.rows(
        "SELECT * FROM kit_sessions WHERE token_hash = ?",
        [String(tokenHash)],
      ) {
      | [dict{"user_id": JSON.String(userId), "expires_at": JSON.Number(expiresAt)}] =>
        Some({tokenHash, userId, expiresAt})
      | _ => None
      },
    remove: async tokenHash =>
      db->Sqlite.write("DELETE FROM kit_sessions WHERE token_hash = ?", [String(tokenHash)]),
  }
}

@module("node:crypto") external randomUUID: unit => string = "randomUUID"

let cookieName = "session"
let sevenDays = 7. *. 24. *. 60. *. 60. *. 1000.

/** `user` is looked up for every request, so that a change of rights counts at
    once. `None` signs the person out. `rights` is what the user may do, as text:
    when it changes, their open pages reload. */
let make = (~store, ~user: string => promise<option<'user>>, ~rights: 'user => string): t<'user> =>
  async request =>
    switch request->Web.cookie(cookieName) {
    | None => None
    | Some(token) =>
      switch await store.find(Hash.sha256(token)) {
      | Some({userId, expiresAt}) if expiresAt > Date.now() =>
        (await user(userId))->Option.map(user => {
          user,
          key: JSON.stringify(Array([String(userId), String(rights(user))])),
        })
      | _ => None
      }
    }

/* Without `Secure` on the developer's own machine only, where there is no TLS. A
 proxy that hid the real host would fail `Web.isSameOrigin` first. */
let setCookie = (request, value, ~maxAge) => {
  let host = Web.url(request).hostname
  let isLocal = ["localhost", "127.0.0.1", "[::1]"]->Array.includes(host)
  let seconds = Float.toInt(maxAge /. 1000.)->Int.toString
  let secure = isLocal ? "" : "; Secure"
  dict{
    "set-cookie": `${cookieName}=${value}; Path=/; HttpOnly; SameSite=Lax; Max-Age=${seconds}${secure}`,
  }
}

let forget = async (store, request) =>
  switch request->Web.cookie(cookieName) {
  | Some(token) => await store.remove(Hash.sha256(token))
  | None => ()
  }

/** For a `Server.publicPost` that has checked who it is. Starts a new session, ends the
    one there was, and goes on to `next`, if that is a path of this site. */
let signIn = async (store, request, ~userId, ~next) => {
  let token = randomUUID() ++ randomUUID()
  let now = Date.now()
  await store.add({tokenHash: Hash.sha256(token), userId, expiresAt: now +. sevenDays}, ~now)
  await store->forget(request)
  Web.redirect(Web.ownPath(next), ~headers=setCookie(request, token, ~maxAge=sevenDays))
}

/** Ends the session of this browser and goes on to `next`. */
let signOut = async (store, request, ~next) => {
  await store->forget(request)
  Web.redirect(Web.ownPath(next), ~headers=setCookie(request, "", ~maxAge=0.))
}
