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

let codec = Codec.variant(denied =>
  switch denied {
  | NotSignedIn => "notSignedIn"
  | NotFound => "notFound"
  | Failed(_) => "failed"
  }
, [_ => NotSignedIn, _ => NotFound, s => Failed(s.field("reference", Codec.string))])
