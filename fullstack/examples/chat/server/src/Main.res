/* The whole server.

   What it costs: a new message sends every open page its whole list again. With
   50 messages in the list that is 7.6 KB per page. For 200 people in a room it
   was 1.5 MB and 43 ms until the last one had it, for 50 people 0.4 MB and 16 ms,
   all on one machine. Sending only what changed would make that a few hundred
   bytes each; Xote Live does not do it.

   There is no "Ben is typing" and no list of who is here. Those are not in the
   storage, so no question to the server has them for an answer. */

open LiveServer
open ChatApp

let db = Sqlite.open_("data/chat.sqlite")
let (session, joining) = People.make(db)
MessageStore.migrate(db)
MessageStore.seed(db, ~at=Date.now())

/* Nothing here is about "real time": after a command, Xote Live answers the
 questions of every open page again. */
let chat = Server.context(
  ~answers=[
    Server.answer(Api.latestIn, async (me, {room, count}) => Ok(
      db->MessageStore.latest(~me, ~room, ~count),
    )),
  ],
  ~commands=Server.commands(Api.commands, async (me, command) =>
    db->MessageStore.send(~me, ~at=Date.now(), command)
  ),
)

Server.start({
  app: App.app,
  assets: "examples/chat/shared/dist",
  session,
  contexts: [joining, chat],
})
