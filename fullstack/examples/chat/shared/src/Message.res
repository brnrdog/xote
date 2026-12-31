/* The rules. They run in the browser and on the server. */

type room = General | Random
let rooms = [General, Random]

/* In the address, too. */
let roomName = room =>
  switch room {
  | General => "general"
  | Random => "random"
  }

/* The browser makes the id, so that it knows its own message when it comes back.
   `sentAt` is the server's clock, and `None` while the message is on its way. */
type t = {id: string, author: string, text: string, sentAt: option<float>}

/* The end of a room, as one person sees it. The oldest message is first. */
type latest = {me: string, messages: array<t>, hasOlder: bool}

type command = Send({id: string, room: room, text: string})
type error = TextMissing | TextTooLong

let longestText = 500
let longestName = 30

/* How many messages a page shows at first, how many "Show older" adds, and where
   that ends: all of them are sent again for every new message. */
let step = 50
let most = 500
let count = asked => Math.Int.max(step, Math.Int.min(most, asked))

/* `Ok` has the command to carry out. */
let check = (Send({id, room, text})) =>
  switch String.trim(text) {
  | "" => Error(TextMissing)
  | text if String.length(text) > longestText => Error(TextTooLong)
  | text => Ok(Send({id, room, text}))
  }

/* There is no password, so a name proves nothing: whoever joins as Ada is Ada. */
let name = typed =>
  switch String.trim(typed) {
  | "" => None
  | name => String.length(name) > longestName ? None : Some(name)
  }

/* The room once this is sent. The server's answer may have it already. */
let sent = (latest, Send({id, text})) =>
  latest.messages->Array.some(message => message.id == id)
    ? latest
    : {...latest, messages: [...latest.messages, {id, author: latest.me, text, sentAt: None}]}
