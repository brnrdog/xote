/* Joining with a name, and leaving. Nothing is checked, so the name itself is the
   user's id: whoever types the same name, letter for letter, is the same person.
   For passwords, see `People.res` of the lunch poll. */

open LiveServer
module Message = ChatApp.Message

let make = db => {
  let sessions = Session.sqlite(db)
  let join = async (request, field) =>
    switch Message.name(field("name")) {
    | Some(name) => Ok(await sessions->Session.signIn(request, ~userId=name, ~next="/"))
    | None => Error(Web.redirect("/join?failed=1"))
    }
  let leave = async (request, _) => Ok(await sessions->Session.signOut(request, ~next="/join"))

  let session = Session.make(~store=sessions, ~user=async name => Some(name), ~rights=_ => "")
  let context = Server.context(
    ~routes=[Server.publicPost("/join", join), Server.publicPost("/leave", leave)],
  )
  (session, context)
}
