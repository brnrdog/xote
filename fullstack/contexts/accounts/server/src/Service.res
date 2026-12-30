/* Accounts on the server: who is asking, and the routes that change it. */

open KitServer

type t = {
  viewer: Web.Request.t => promise<option<Accounts.User.t>>,
  agents: unit => promise<array<Accounts.User.t>>,
  answers: array<Server.answer<option<Accounts.User.t>>>,
  signIn: (Web.Request.t, ~changed: unit => unit) => promise<Web.Response.t>,
  signOut: (Web.Request.t, ~changed: unit => unit) => promise<Web.Response.t>,
}

@module("node:crypto") external randomUUID: unit => string = "randomUUID"

let cookieName = "session"
let sevenDays = 7. *. 24. *. 60. *. 60. *. 1000.

/* Only the hash of a token is stored, so a stolen database signs nobody in. */
let tokenHash = Server.hash

let setCookie = (value, ~maxAge, ~secure) =>
  dict{
    "set-cookie": `${cookieName}=${value}; Path=/; HttpOnly; SameSite=Lax; Max-Age=${Int.toString(
        maxAge,
      )}${secure ? "; Secure" : ""}`,
  }

/* `next` comes from the URL. Only a path of this site is followed. */
let ownPath = next =>
  switch Web.Url.make("http://here" ++ next) {
  | {host: "here", pathname, search} if next->String.startsWith("/") && !(pathname->String.startsWith("//")) =>
    pathname ++ search
  | _ => "/"
  | exception _ => "/"
  }

/* Signing in and out call `changed` because they are not commands, and the open
   pages of the person have to notice. */
let make = (~store: AccountsStore.t, ~secureCookies: bool): t => {
  let viewer = async request =>
    switch request->Web.cookie(cookieName) {
    | None => None
    | Some(token) => await store.userOfSession(tokenHash(token), ~now=Date.now())
    }

  /* Compared when there is no such account, so that both answers take as long. */
  let nobody = Password.hash(randomUUID())

  let signIn = async (request, ~changed) =>
    if !Web.isSameOrigin(request) {
      Web.text(~status=403, "Sign in from this site's own page.")
    } else {
      /* A form's body reads like the query of a URL. */
      let form = Web.Url.make("http://here/?" ++ await Web.Request.text(request))
      let field = name => form->Web.Url.param(name)->Option.getOr("")
      let next = ownPath(field("next"))
      let account = await store.accountByEmail(field("email")->String.trim->String.toLowerCase)
      let hashed = account->Option.mapOr(nobody, account => account.passwordHash)
      switch (Password.matches(field("password"), hashed), account) {
      | (true, Some({user})) =>
        let token = randomUUID() ++ randomUUID()
        let now = Date.now()
        let session = {
          AccountsStore.tokenHash: tokenHash(token),
          userId: user.id,
          expiresAt: now +. sevenDays,
        }
        await store.addSession(session, ~now)
        switch request->Web.cookie(cookieName) {
        | Some(old) => await store.removeSession(tokenHash(old))
        | None => ()
        }
        changed()
        Web.redirect(
          next,
          ~headers=setCookie(token, ~maxAge=Float.toInt(sevenDays /. 1000.), ~secure=secureCookies),
        )
      | _ => Web.redirect(`/sign-in?failed=1&next=${encodeURIComponent(next)}`)
      }
    }

  let signOut = async (request, ~changed) =>
    if !Web.isSameOrigin(request) {
      Web.text(~status=403, "Sign out from this site's own page.")
    } else {
      switch request->Web.cookie(cookieName) {
      | Some(token) => await store.removeSession(tokenHash(token))
      | None => ()
      }
      changed()
      Web.redirect("/sign-in", ~headers=setCookie("", ~maxAge=0, ~secure=secureCookies))
    }

  {
    viewer,
    agents: store.agents,
    answers: [
      Server.answer(Accounts.Api.me, async (viewer, ()) =>
        switch viewer {
        | Some(user) => Ok(user)
        | None => Error(Kit.Denied.NotSignedIn)
        }
      ),
    ],
    signIn,
    signOut,
  }
}
