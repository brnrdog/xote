/* What the browser can ask and tell the server, and how it travels as JSON. */

/* A field that `encode` forgets is a compile error. */
@@warning("+9")

open Poll

let person: Kit.Codec.t<person> = {
  encode: ({id, name}) => JSON.Object(dict{"id": JSON.String(id), "name": JSON.String(name)}),
  decode: json =>
    switch json {
    | JSON.Object(dict{"id": JSON.String(id), "name": JSON.String(name)}) => Some({id, name})
    | _ => None
    },
}

let place: Kit.Codec.t<place> = {
  encode: ({id, name, proposedBy, otherVotes, hasMyVote}) => JSON.Object(
    dict{
      "id": JSON.String(id),
      "name": JSON.String(name),
      "proposedBy": person.encode(proposedBy),
      "otherVotes": JSON.Number(Int.toFloat(otherVotes)),
      "hasMyVote": JSON.Boolean(hasMyVote),
    },
  ),
  decode: json =>
    switch json {
    | JSON.Object(dict{
        "id": JSON.String(id),
        "name": JSON.String(name),
        "proposedBy": proposedBy,
        "otherVotes": JSON.Number(otherVotes),
        "hasMyVote": JSON.Boolean(hasMyVote),
      }) =>
      person.decode(proposedBy)->Option.map(proposedBy => {
        id,
        name,
        proposedBy,
        otherVotes: Float.toInt(otherVotes),
        hasMyVote,
      })
    | _ => None
    },
}

let places = Kit.Codec.array(place)

let poll: Kit.Codec.t<Poll.t> = {
  encode: ({me, day, places: all}) => JSON.Object(
    dict{"me": person.encode(me), "day": JSON.String(day), "places": places.encode(all)},
  ),
  decode: json =>
    switch json {
    | JSON.Object(dict{"me": me, "day": JSON.String(day), "places": all}) =>
      switch (person.decode(me), places.decode(all)) {
      | (Some(me), Some(places)) => Some({me, day, places})
      | _ => None
      }
    | _ => None
    },
}

let command: Kit.Codec.t<command> = {
  encode: command => {
    let (kind, value) = switch command {
    | Propose({name}) => ("propose", name)
    | Vote({placeId}) => ("vote", placeId)
    | Withdraw({placeId}) => ("withdraw", placeId)
    }
    JSON.Object(dict{"kind": JSON.String(kind), "value": JSON.String(value)})
  },
  decode: json =>
    switch json {
    | JSON.Object(dict{"kind": JSON.String(kind), "value": JSON.String(value)}) =>
      switch kind {
      | "propose" => Some(Propose({name: value}))
      | "vote" => Some(Vote({placeId: value}))
      | "withdraw" => Some(Withdraw({placeId: value}))
      | _ => None
      }
    | _ => None
    },
}

let nameOfError = error =>
  switch error {
  | NameMissing => "nameMissing"
  | NameTooLong => "nameTooLong"
  | AlreadyProposed => "alreadyProposed"
  | PlaceGone => "placeGone"
  | NotYours => "notYours"
  | HasVotes => "hasVotes"
  }

let error = Kit.Codec.named(
  nameOfError,
  [NameMissing, NameTooLong, AlreadyProposed, PlaceGone, NotYours, HasVotes],
)

let today: Kit.Query.t<unit, Poll.t> = {
  name: "lunch.today",
  input: Kit.Codec.unit,
  output: poll,
}

let commands: Kit.Commands.t<command, error> = {context: "lunch", command, error}
