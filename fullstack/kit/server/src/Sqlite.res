type t
type statement

/* Loaded here and not on import: Node warns that it is experimental, and an app
   without a database should not say so. */
let openFile: string => t = %raw(`(file) =>
  new (process.getBuiltinModule("node:sqlite").DatabaseSync)(file)`)
@send external exec: (t, string) => unit = "exec"
@send external prepare: (t, string) => statement = "prepare"
@send @variadic external run: (statement, array<JSON.t>) => unit = "run"
@send @variadic external all: (statement, array<JSON.t>) => array<dict<JSON.t>> = "all"

let rows = (db, sql, values) => db->prepare(sql)->all(values)
let write = (db, sql, values) => {
  /* SQLite would keep what is before it, and say nothing. */
  if values->Array.some(value =>
    switch value {
    | JSON.String(text) => text->String.includes("\u0000")
    | _ => false
    }
  ) {
    JsError.throwWithMessage("A text with a NUL character cannot be stored.")
  }
  db->prepare(sql)->run(values)
}

let transaction = (db, fn) => {
  db->exec("BEGIN IMMEDIATE")
  switch {
    let result = fn()
    db->exec("COMMIT")
    result
  } {
  | result => result
  | exception error =>
    db->exec("ROLLBACK")
    throw(error)
  }
}

@module("node:fs") external mkdirSync: (string, {"recursive": bool}) => unit = "mkdirSync"
@module("node:path") external dirname: string => string = "dirname"

let open_ = file => {
  mkdirSync(dirname(file), {"recursive": true})
  let db = openFile(file)
  db->exec("PRAGMA journal_mode = WAL; PRAGMA foreign_keys = ON; PRAGMA busy_timeout = 2000")
  db->exec("CREATE TABLE IF NOT EXISTS migrations (context TEXT PRIMARY KEY, done REAL NOT NULL)")
  db
}

let migrate = (db, ~context, steps) =>
  db->transaction(() => {
    let done = switch db->rows("SELECT done FROM migrations WHERE context = ?", [String(context)]) {
    | [dict{"done": JSON.Number(done)}] => Float.toInt(done)
    | _ => 0
    }
    if done > Array.length(steps) {
      JsError.throwWithMessage(
        `The database has had ${Int.toString(done)} migrations of "${context}" and this version of the app knows ${Int.toString(
            Array.length(steps),
          )}. Run the newer version.`,
      )
    }
    steps->Array.slice(~start=done)->Array.forEach(step => db->exec(step))
    db->write(
      "INSERT OR REPLACE INTO migrations VALUES (?, ?)",
      [String(context), Number(Array.length(steps)->Int.toFloat)],
    )
  })
