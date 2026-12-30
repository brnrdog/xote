/* What the browser can ask of Accounts. It has no commands: signing in and out
   are forms, because they change who is asking. See `AccountsServer.Service`. */

/* The person signed in. Denied to a visitor who is not. */
let me: Kit.Query.t<unit, User.t> = {
  name: "accounts.me",
  input: Kit.Codec.unit,
  output: UserCodec.user,
}

let queries = [me.name]
