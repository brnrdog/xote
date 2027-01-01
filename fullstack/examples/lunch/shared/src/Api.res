/* What the browser can ask and tell the server, and how it travels as JSON. */

open Poll
open Live.Codec

let person = object((s): person => {id: s.field("id", string), name: s.field("name", string)})

let place = object(s => {
  id: s.field("id", string),
  name: s.field("name", string),
  proposedBy: s.field("proposedBy", person),
  otherVotes: s.field("otherVotes", int),
  hasMyVote: s.field("hasMyVote", bool),
})

let poll = object((s): Poll.t => {
  me: s.field("me", person),
  day: s.field("day", string),
  places: s.field("places", array(place)),
})

let command = variant(command =>
  switch command {
  | Propose(_) => "propose"
  | Vote(_) => "vote"
  | Withdraw(_) => "withdraw"
  }
, [
  s => Propose({name: s.field("name", string)}),
  s => Vote({placeId: s.field("placeId", string)}),
  s => Withdraw({placeId: s.field("placeId", string)}),
])

let nameOfError = error =>
  switch error {
  | NameMissing => "nameMissing"
  | NameTooLong => "nameTooLong"
  | AlreadyProposed => "alreadyProposed"
  | PlaceGone => "placeGone"
  | NotYours => "notYours"
  | HasVotes => "hasVotes"
  }

let error = named(
  nameOfError,
  [NameMissing, NameTooLong, AlreadyProposed, PlaceGone, NotYours, HasVotes],
)

let today: Live.Query.t<unit, Poll.t> = {
  name: "lunch.today",
  input: unit,
  output: poll,
}

let commands: Live.Commands.t<command, error> = {context: "lunch", command, error}
