/* The messages of all rooms, for ever. */

open LiveServer
module Message = ChatApp.Message

let migrations = [
  `CREATE TABLE messages (
     position INTEGER PRIMARY KEY,
     id TEXT NOT NULL UNIQUE,
     room TEXT NOT NULL,
     author TEXT NOT NULL,
     text TEXT NOT NULL,
     sent_at REAL NOT NULL
   );
   CREATE INDEX messages_by_room ON messages (room, position)`,
]

let migrate = db => db->Sqlite.migrate(~context="chat", migrations)

let messageOfRow = (row): Message.t =>
  switch row {
  | dict{
      "id": JSON.String(id),
      "author": JSON.String(author),
      "text": JSON.String(text),
      "sent_at": JSON.Number(sentAt),
    } => {id, author, text, sentAt: Some(sentAt)}
  | _ => JsError.throwWithMessage("A row of `messages` has a missing column or a wrong type.")
  }

let latest = (db, ~me, ~room, ~count): Message.latest => {
  let count = Message.count(count)
  /* One more than asked for tells whether there are older ones. */
  let found =
    db->Sqlite.rows(
      "SELECT * FROM messages WHERE room = ? ORDER BY position DESC LIMIT ?",
      [String(Message.roomName(room)), Number(Int.toFloat(count + 1))],
    )
  {
    me,
    messages: found->Array.slice(~start=0, ~end=count)->Array.toReversed->Array.map(messageOfRow),
    hasOlder: Array.length(found) > count && count < Message.most,
  }
}

/* An id that is there already is the same message once more. */
let send = (db, ~me, ~at, command) =>
  Message.check(command)->Result.map((Send({id, room, text})) =>
    db->Sqlite.write(
      `INSERT INTO messages (id, room, author, text, sent_at) VALUES (?, ?, ?, ?, ?)
       ON CONFLICT (id) DO NOTHING`,
      [String(id), String(Message.roomName(room)), String(me), String(text), Number(at)],
    )
  )

@module("node:crypto") external randomUUID: unit => string = "randomUUID"

/* So that the first look is not at an empty room. */
let seed = (db, ~at) =>
  if db->Sqlite.rows("SELECT id FROM messages LIMIT 1", []) == [] {
    [
      (
        "Ada",
        Message.General,
        "Welcome! Open this page in a second browser and join as somebody else.",
      ),
      ("Ben", General, "What you write there shows up here at once."),
      ("Cleo", Random, "Has anybody watered the plants?"),
    ]->Array.forEach(((me, room, text)) =>
      db->send(~me, ~at, Send({id: randomUUID(), room, text}))->ignore
    )
  }
