open Testing.Test
open Message

let hello = {id: "m1", author: "Ben", text: "Hello", sentAt: Some(1.)}
let latest = {me: "Ada", messages: [hello], hasOlder: false}
let send = text => Send({id: "m2", room: General, text})

test("a message has a text, and not too long a one", () => {
  equal(check(send("  Hi ")), Ok(send("Hi")))
  equal(check(send("  ")), Error(TextMissing))
  equal(check(send(String.repeat("x", longestText))), Ok(send(String.repeat("x", longestText))))
  equal(check(send(String.repeat("x", longestText + 1))), Error(TextTooLong))
})

test("a name is anything short", () => {
  equal(name(" Ada "), Some("Ada"))
  equal(name(" "), None)
  equal(name(String.repeat("x", longestName + 1)), None)
})

test("a page shows from 50 to 500 messages", () => {
  equal([-1, 0, 50, 70, 500, 501]->Array.map(count), [50, 50, 50, 70, 500, 500])
})

test("a sent message is last, without a time, and there once", () => {
  let after = latest->sent(send("Hi"))
  equal(after.messages, [hello, {id: "m2", author: "Ada", text: "Hi", sentAt: None}])
  equal(after->sent(send("Hi")), after)
})

test("everything survives the trip", () => {
  roundTrip(
    ~encode=Api.latest.encode,
    ~decode=Api.latest.decode,
    [latest, {...latest->sent(send("Hi")), hasOlder: true}],
  )
  roundTrip(
    ~encode=Api.asked.encode,
    ~decode=Api.asked.decode,
    rooms->Array.map((room): Api.asked => {room, count: 100}),
  )
  let id = "00000000-0000-4000-8000-000000000000"
  roundTrip(
    ~encode=Api.command.encode,
    ~decode=Api.command.decode,
    [Send({id, room: Random, text: "Hi"})],
  )
  equal(Api.command.decode(Api.command.encode(Send({id: id ++ "0", room: Random, text: "Hi"}))), None)
  roundTrip(~encode=Api.error.encode, ~decode=Api.error.decode, [TextMissing, TextTooLong])
})
