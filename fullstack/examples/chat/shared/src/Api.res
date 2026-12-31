/* What the browser can ask and tell the server, and how it travels as JSON. */

/* A field that `encode` forgets is a compile error. */
@@warning("+9")

let room = Kit.Codec.named(Message.roomName, Message.rooms)

let message: Kit.Codec.t<Message.t> = {
  encode: ({id, author, text, sentAt}) => JSON.Object(
    dict{
      "id": JSON.String(id),
      "author": JSON.String(author),
      "text": JSON.String(text),
      "sentAt": sentAt->Option.mapOr(JSON.Null, at => JSON.Number(at)),
    },
  ),
  decode: json =>
    switch json {
    | JSON.Object(dict{
        "id": JSON.String(id),
        "author": JSON.String(author),
        "text": JSON.String(text),
        "sentAt": sentAt,
      }) =>
      switch sentAt {
      | JSON.Number(at) => Some({id, author, text, sentAt: Some(at)})
      | JSON.Null => Some({id, author, text, sentAt: None})
      | _ => None
      }
    | _ => None
    },
}

let messages = Kit.Codec.array(message)

let latest: Kit.Codec.t<Message.latest> = {
  encode: ({me, messages: all, hasOlder}) => JSON.Object(
    dict{
      "me": JSON.String(me),
      "messages": messages.encode(all),
      "hasOlder": JSON.Boolean(hasOlder),
    },
  ),
  decode: json =>
    switch json {
    | JSON.Object(dict{
        "me": JSON.String(me),
        "messages": all,
        "hasOlder": JSON.Boolean(hasOlder),
      }) =>
      messages.decode(all)->Option.map((messages): Message.latest => {me, messages, hasOlder})
    | _ => None
    },
}

type asked = {room: Message.room, count: int}

let asked: Kit.Codec.t<asked> = {
  encode: ({room: inRoom, count}) => JSON.Object(
    dict{"room": room.encode(inRoom), "count": JSON.Number(Int.toFloat(count))},
  ),
  decode: json =>
    switch json {
    | JSON.Object(dict{"room": inRoom, "count": JSON.Number(count)}) =>
      room.decode(inRoom)->Option.map(room => {room, count: Float.toInt(count)})
    | _ => None
    },
}

let command: Kit.Codec.t<Message.command> = {
  encode: (Send({id, room: inRoom, text})) => JSON.Object(
    dict{"id": JSON.String(id), "room": room.encode(inRoom), "text": JSON.String(text)},
  ),
  decode: json =>
    switch json {
    /* Everybody in the room receives the id: nothing longer than a UUID. */
    | JSON.Object(dict{"id": JSON.String(id), "room": inRoom, "text": JSON.String(text)})
      if String.length(id) == 36 =>
      room.decode(inRoom)->Option.map((room): Message.command => Send({id, room, text}))
    | _ => None
    },
}

let nameOfError = (error: Message.error) =>
  switch error {
  | TextMissing => "textMissing"
  | TextTooLong => "textTooLong"
  }

let error = Kit.Codec.named(nameOfError, [TextMissing, TextTooLong])

let latestIn: Kit.Query.t<asked, Message.latest> = {
  name: "chat.latest",
  input: asked,
  output: latest,
}

let commands: Kit.Commands.t<Message.command, Message.error> = {context: "chat", command, error}
