open Testing.Test
module Message = ChatApp.Message

let open_ = () => {
  let db = LiveServer.Sqlite.open_(":memory:")
  MessageStore.migrate(db)
  db
}
let send = (db, me, room: Message.room, text, ~id=text) =>
  db->MessageStore.send(~me, ~at=1., Send({id, room, text}))
let latest = (db, room: Message.room, ~count=0) => db->MessageStore.latest(~me="Ada", ~room, ~count)
let texts = (latest: Message.latest) => latest.messages->Array.map(message => message.text)

let hasOlder = (latest: Message.latest) => latest.hasOlder

test("each room has its own messages, the oldest first", () => {
  let db = open_()
  equal(db->send("Ada", General, "one"), Ok())
  equal(db->send("Ben", Random, "elsewhere"), Ok())
  equal(db->send("Ben", General, " two "), Ok())
  equal(
    db->latest(General),
    {
      me: "Ada",
      messages: [
        {id: "one", author: "Ada", text: "one", sentAt: Some(1.)},
        {id: " two ", author: "Ben", text: "two", sentAt: Some(1.)},
      ],
      hasOlder: false,
    },
  )
  equal(db->latest(Random)->texts, ["elsewhere"])
})

test("nothing is kept of a refused message, or of one that comes twice", () => {
  let db = open_()
  equal(db->send("Ada", General, " "), Error(TextMissing))
  equal(db->send("Ada", General, "one", ~id="m1"), Ok())
  equal(db->send("Ben", General, "other", ~id="m1"), Ok())
  equal(db->latest(General)->texts, ["one"])
})

test("only the latest are read, and it says whether there are older ones", () => {
  let db = open_()
  let sendUpTo = (from, to) =>
    for i in from to to {
      db->send("Ada", General, Int.toString(i))->ignore
    }
  sendUpTo(1, 50)
  equal(db->latest(General)->hasOlder, false)
  sendUpTo(51, 51)
  equal(db->latest(General)->hasOlder, true)
  equal(db->latest(General)->texts->Array.get(0), Some("2"))
  equal(db->latest(General)->texts->Array.at(-1), Some("51"))
  equal(db->latest(General, ~count=100)->texts->Array.length, 51)
  sendUpTo(52, 600)
  /* However many are asked for. */
  let all = db->latest(General, ~count=9999)
  equal((all.messages->Array.length, all.hasOlder), (500, false))
})

test("an empty database gets a few messages, once", () => {
  let db = open_()
  db->MessageStore.seed(~at=1.)
  db->MessageStore.seed(~at=1.)
  equal(Message.rooms->Array.map(room => db->latest(room)->texts->Array.length), [2, 1])
})
