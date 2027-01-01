/* The whole server. */

open LiveServer
open GuestbookApp

let context = () => {
  /* The storage. It is empty again after a restart. */
  let entries = ref([])
  Server.context(
    ~answers=[Server.answer(Api.entries, async (_, ()) => Ok(entries.contents))],
    ~commands=Server.commands(Api.commands, async (_, entry) =>
      Guestbook.sign(entry)->Result.map(entry => entries := [...entries.contents, entry])
    ),
  )
}

Server.start({
  app: App.app,
  assets: "examples/minimal/shared/dist",
  session: Session.none,
  contexts: [context()],
})
