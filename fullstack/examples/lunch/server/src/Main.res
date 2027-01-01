/* The whole server. */

open LiveServer
open LunchApp

let db = Sqlite.open_("data/lunch.sqlite")
let (session, signingIn) = People.make(db)
PollStore.migrate(db)

/* A new poll starts at midnight, by the clock of the server. A page that is open
 then shows the old one until the next command of anybody. */
let today = () => {
  let now = Date.make()
  let two = number => Int.toString(number)->String.padStart(2, "0")
  `${Int.toString(Date.getFullYear(now))}-${two(Date.getMonth(now) + 1)}-${two(Date.getDate(now))}`
}

Demo.fill(db, ~day=today())

let poll = Server.context(
  ~answers=[Server.answer(Api.today, async (me, ()) => Ok(db->PollStore.read(~me, ~day=today())))],
  ~commands=Server.commands(Api.commands, async (me, command) =>
    db->PollStore.carryOut(~me, ~day=today(), command)
  ),
)

Server.start({
  app: App.app,
  assets: "examples/lunch/shared/dist",
  session,
  contexts: [signingIn, poll],
})
