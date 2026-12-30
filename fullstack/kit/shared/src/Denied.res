/***
Why the server did not answer a question, or did not consider a command.
A rule that turns a command down is something else: that is the context's own
error type.
*/

/**
- `NotSignedIn`: the app sends the visitor to its sign-in page.
- `NotFound`: also for something that exists and this viewer may not see.
- `Failed(reference)`: a fault. The server's log has the details under `reference`.
*/
type t =
  | NotSignedIn
  | NotFound
  | Failed(string)

let codec: Codec.t<t> = Codec.make(
  ~encode=denied =>
    switch denied {
    | NotSignedIn => JSON.String("notSignedIn")
    | NotFound => JSON.String("notFound")
    | Failed(reference) => JSON.Object(dict{"failed": JSON.String(reference)})
    },
  ~decode=json =>
    switch json {
    | JSON.String("notSignedIn") => Some(NotSignedIn)
    | JSON.String("notFound") => Some(NotFound)
    | JSON.Object(dict{"failed": JSON.String(reference)}) => Some(Failed(reference))
    | _ => None
    },
)
