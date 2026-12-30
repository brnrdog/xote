type t =
  | NotSignedIn
  | Forbidden
  | NotFound
  | Failed(string)

let codec: Codec.t<t> = Codec.make(
  ~encode=denied =>
    switch denied {
    | NotSignedIn => JSON.String("notSignedIn")
    | Forbidden => JSON.String("forbidden")
    | NotFound => JSON.String("notFound")
    | Failed(reference) => JSON.Object(dict{"failed": JSON.String(reference)})
    },
  ~decode=json =>
    switch json {
    | JSON.String("notSignedIn") => Some(NotSignedIn)
    | JSON.String("forbidden") => Some(Forbidden)
    | JSON.String("notFound") => Some(NotFound)
    | JSON.Object(dict{"failed": JSON.String(reference)}) => Some(Failed(reference))
    | _ => None
    },
)
