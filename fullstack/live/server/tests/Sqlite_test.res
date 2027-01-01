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

test("a text that would be cut is refused", () => {
  let db = database()
  let insert = text => db->Sqlite.write("INSERT INTO parents VALUES (?)", [JSON.String(text)])
  equal(throws(() => insert("before\u0000after")), true)
  equal(count(db), 0)
})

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

@module("node:fs") external mkdtempSync: string => string = "mkdtempSync"
@module("node:fs") external rmSync: (string, {"recursive": bool}) => unit = "rmSync"
@module("node:os") external tmpdir: unit => string = "tmpdir"

test("nobody else writes between what a transaction reads and what it writes", () => {
  let directory = mkdtempSync(tmpdir() ++ "/sqlite-")
  let ours = Sqlite.open_(directory ++ "/a.sqlite")
  let theirs = Sqlite.open_(directory ++ "/a.sqlite")
  ours->Sqlite.write("CREATE TABLE a (x)", [])
  let _ = theirs->Sqlite.rows("PRAGMA busy_timeout = 0", [])
  ours->Sqlite.transaction(() => {
    let _ = ours->Sqlite.rows("SELECT * FROM a", [])
    equal(throws(() => theirs->Sqlite.write("INSERT INTO a VALUES (1)", [])), true)
  })
  theirs->Sqlite.write("INSERT INTO a VALUES (1)", [])
  rmSync(directory, {"recursive": true})
})

test("migrations run once, and an older app refuses a newer database", () => {
  let db = Sqlite.open_(":memory:")
  let steps = ["CREATE TABLE a (x)", "CREATE TABLE b (x)"]
  db->Sqlite.migrate(~context="c", steps)
  db->Sqlite.migrate(~context="c", steps)
  equal(throws(() => db->Sqlite.migrate(~context="c", ["CREATE TABLE a (x)"])), true)
  db->Sqlite.migrate(~context="c", steps)
})
