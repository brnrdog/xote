/* Accounts on the server: who is asking, and signing in and out. */

open KitServer

type t = {
  session: Session.t<Accounts.User.t>,
  context: Server.context<Accounts.User.t>,
  agents: unit => promise<array<Accounts.User.t>>,
}

let make = (~store: AccountsStore.t, ~sessions: Session.store): t => {
  /* Compared when there is no such account, so that both answers take as long. */
  let nobody = Password.hash("nobody")

  let signIn = async (request, field) => {
    let next = field("next")
    let account = await store.accountByEmail(field("email")->String.trim->String.toLowerCase)
    let hashed = account->Option.mapOr(nobody, account => account.passwordHash)
    switch (Password.matches(field("password"), hashed), account) {
    | (true, Some({user})) => Ok(await sessions->Session.signIn(request, ~userId=user.id, ~next))
    | _ => Error(Web.redirect(`/sign-in?failed=1&next=${encodeURIComponent(Web.ownPath(next))}`))
    }
  }

  {
    session: Session.make(~store=sessions, ~user=store.user, ~key=Accounts.User.key),
    context: Server.context(
      ~answers=[Server.answer(Accounts.Api.me, async (user, ()) => Ok(user))],
      ~routes=[
        Server.post("/sign-in", signIn),
        Server.post("/sign-out", async (request, _) => Ok(
          await sessions->Session.signOut(request, ~next="/sign-in"),
        )),
      ],
    ),
    agents: store.agents,
  }
}
