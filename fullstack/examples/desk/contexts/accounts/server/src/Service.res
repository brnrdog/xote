/* Accounts on the server: who is asking, and signing in and out. */

open LiveServer

type t = {
  session: Session.t<Accounts.User.t>,
  context: Server.context<Accounts.User.t>,
  agents: unit => promise<array<Accounts.User.t>>,
}

let make = (~store: AccountsStore.t, ~sessions: Session.store): t => {
  let signIn = async (request, field) => {
    let next = field("next")
    let account = await store.accountByEmail(field("email")->String.trim->String.toLowerCase)
    let isRight = field("password")->Password.matches(account->Option.map(a => a.passwordHash))
    switch (isRight, account) {
    | (true, Some({user})) => Ok(await sessions->Session.signIn(request, ~userId=user.id, ~next))
    | _ => Error(Web.redirect(`/sign-in?failed=1&next=${encodeURIComponent(Web.ownPath(next))}`))
    }
  }

  {
    session: Session.make(~store=sessions, ~user=store.user, ~rights=user =>
      Accounts.User.roleName(user.role)
    ),
    context: Server.context(
      ~answers=[Server.answer(Accounts.Api.me, async (user, ()) => Ok(user))],
      ~routes=[
        Server.publicPost("/sign-in", signIn),
        Server.publicPost("/sign-out", async (request, _) => Ok(
          await sessions->Session.signOut(request, ~next="/sign-in"),
        )),
      ],
    ),
    agents: store.agents,
  }
}
