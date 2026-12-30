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
