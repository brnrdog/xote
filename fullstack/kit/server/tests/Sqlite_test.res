open Testing.Test

let database = () => {
  let db = Sqlite.open_(":memory:")
  db->Sqlite.migrate(
    ~context="test",
    [
      `CREATE TABLE parents (id TEXT PRIMARY KEY);
       CREATE TABLE children (parent TEXT REFERENCES parents (id) DEFERRABLE INITIALLY DEFERRED)`,
    ],
  )
  db
}
let count = db => db->Sqlite.rows("SELECT id FROM parents", [])->Array.length
let throws = fn =>
  switch fn() {
  | _ => false
  | exception _ => true
  }

test("a transaction keeps nothing of what a failing function wrote", () => {
  let db = database()
  let fails = () =>
    db->Sqlite.transaction(() => {
      db->Sqlite.write("INSERT INTO parents VALUES ('a')", [])
      JsError.throwWithMessage("bug")
    })
  equal(throws(fails), true)
  equal(count(db), 0)
})

test("a commit that fails does not stand in the way of the next one", () => {
  let db = database()
  /* The reference is only checked when the transaction ends. */
  let fails = () =>
    db->Sqlite.transaction(() => db->Sqlite.write("INSERT INTO children VALUES ('none')", []))
  equal(throws(fails), true)
  db->Sqlite.transaction(() => db->Sqlite.write("INSERT INTO parents VALUES ('a')", []))
  equal(count(db), 1)
})

test("migrations run once, and an older app refuses a newer database", () => {
  let db = Sqlite.open_(":memory:")
  let steps = ["CREATE TABLE a (x)", "CREATE TABLE b (x)"]
  db->Sqlite.migrate(~context="c", steps)
  db->Sqlite.migrate(~context="c", steps)
  equal(throws(() => db->Sqlite.migrate(~context="c", ["CREATE TABLE a (x)"])), true)
  db->Sqlite.migrate(~context="c", steps)
})
