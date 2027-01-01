/* People and places to try the app with. Take `Demo.fill` out of `Main.res`
 before anybody else can reach the server: everybody knows the password. */

open LiveServer
module Poll = LunchApp.Poll

let ada: Poll.person = {id: "ada", name: "Ada"}
let ben: Poll.person = {id: "ben", name: "Ben"}
let cleo: Poll.person = {id: "cleo", name: "Cleo"}
let password = "demo"

/* Only while there is nobody. */
let people = db =>
  if db->Sqlite.rows("SELECT id FROM people LIMIT 1", []) == [] {
    [ada, ben, cleo]->Array.forEach(({id, name}) =>
      db->Sqlite.write(
        "INSERT INTO people (id, name, password_hash) VALUES (?, ?, ?)",
        [String(id), String(name), String(Password.hash(password))],
      )
    )
  }

/* Only while the day has no places, so one that was withdrawn stays away as long
 as another is left. After the last one goes, the next start adds these again. */
let places = (db, ~day) =>
  if (db->PollStore.read(~me=ada, ~day)).places == [] {
    [(ada, "Noodle bar"), (ben, "Taco truck")]->Array.forEach(((me, name)) =>
      db->PollStore.carryOut(~me, ~day, Propose({name: name}))->Result.getOrThrow
    )
  }

let fill = (db, ~day) => {
  people(db)

  /* Somebody may have put other people in their place. */
  if [ada, ben, cleo]->Array.every(({id}) => db->People.byId(id) != None) {
    places(db, ~day)
    Console.log(`Sign in as Ada, Ben or Cleo, with the password "${password}".`)
  }
}
