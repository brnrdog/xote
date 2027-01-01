/* What the browser can ask and tell the server, and how it travels as JSON. */

open! Live.Codec

let room = named(Message.roomName, Message.rooms)

let message = object((s): Message.t => {
  id: s.field("id", string),
  author: s.field("author", string),
  text: s.field("text", string),
  sentAt: s.field("sentAt", option(float)),
})

let latest = object((s): Message.latest => {
  me: s.field("me", string),
  messages: s.field("messages", array(message)),
  hasOlder: s.field("hasOlder", bool),
})

type asked = {room: Message.room, count: int}

let asked = object(s => {room: s.field("room", room), count: s.field("count", int)})

/* Everybody in the room receives the id: nothing longer than a UUID. */
let id = {
  ...string,
  decode: json => string.decode(json)->Option.filter(id => String.length(id) == 36),
}

let command = object((s): Message.command => Send({
  id: s.field("id", id),
  room: s.field("room", room),
  text: s.field("text", string),
}))

let nameOfError = (error: Message.error) =>
  switch error {
  | TextMissing => "textMissing"
  | TextTooLong => "textTooLong"
  }

let error = named(nameOfError, [TextMissing, TextTooLong])

let latestIn: Live.Query.t<asked, Message.latest> = {
  name: "chat.latest",
  input: asked,
  output: latest,
}

let commands: Live.Commands.t<Message.command, Message.error> = {context: "chat", command, error}
