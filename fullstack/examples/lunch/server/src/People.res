/* Who takes part, and signing in and out. */

open KitServer

type person = Lunch.Poll.person
type account = {person: person, passwordHash: string}

let migrations = [
  `CREATE TABLE people (
     id TEXT PRIMARY KEY,
     name TEXT NOT NULL UNIQUE COLLATE NOCASE,
     password_hash TEXT NOT NULL
   )`,
]

let accountOfRow = row =>
  switch row {
  | dict{
      "id": JSON.String(id),
      "name": JSON.String(name),
      "password_hash": JSON.String(passwordHash),
    } => {person: {id, name}, passwordHash}
  | _ => JsError.throwWithMessage("A row of `people` has a missing column or a wrong type.")
  }

let find = (db, sql, value) =>
  db->Sqlite.rows(sql, [JSON.String(value)])->Array.get(0)->Option.map(accountOfRow)
let byId = (db, id) => db->find("SELECT * FROM people WHERE id = ?", id)
let byName = (db, name) => db->find("SELECT * FROM people WHERE name = ?", name)

/* People to try the app with. Does nothing once there is anybody. */
let seed = db =>
  if db->Sqlite.rows("SELECT id FROM people LIMIT 1", []) == [] {
    [("ada", "Ada"), ("ben", "Ben"), ("cleo", "Cleo")]->Array.forEach(((id, name)) =>
      db->Sqlite.write(
        "INSERT INTO people (id, name, password_hash) VALUES (?, ?, ?)",
        [String(id), String(name), String(Password.hash("demo"))],
      )
    )
    Console.log(`Added Ada, Ben and Cleo. Everybody's password is "demo".`)
  }

let make = db => {
  db->Sqlite.migrate(~context="people", migrations)
  seed(db)
  let sessions = Session.sqlite(db)

  let signIn = async (request, field) => {
    let account = db->byName(field("name")->String.trim)
    let isRight = field("password")->Password.matches(account->Option.map(a => a.passwordHash))
    switch (isRight, account) {
    | (true, Some({person})) =>
      Ok(await sessions->Session.signIn(request, ~userId=person.id, ~next="/"))
    | _ => Error(Web.redirect("/sign-in?failed=1"))
    }
  }
  let signOut = async (request, _) => Ok(
    await sessions->Session.signOut(request, ~next="/sign-in"),
  )

  let session = Session.make(
    ~store=sessions,
    ~user=async id => db->byId(id)->Option.map(account => account.person),
    /* Everybody may do the same. */
    ~rights=_ => "",
  )
  let context = Server.context(
    ~routes=[Server.publicPost("/sign-in", signIn), Server.publicPost("/sign-out", signOut)],
  )
  (session, context)
}
