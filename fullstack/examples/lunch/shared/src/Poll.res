/* The rules. They run in the browser and on the server. */

type person = {id: string, name: string}

/* `otherVotes` leaves out the viewer's own, so nobody is told who voted for what. */
type place = {id: string, name: string, proposedBy: person, otherVotes: int, hasMyVote: bool}

/* Today's poll, as one person sees it. Places are in the order they were proposed. */
type t = {me: person, day: string, places: array<place>}

type command = Propose({name: string}) | Vote({placeId: string}) | Withdraw({placeId: string})
type error = NameMissing | NameTooLong | AlreadyProposed | PlaceGone | NotYours | HasVotes

let longestName = 60

let votes = place => place.otherVotes + (place.hasMyVote ? 1 : 0)

let sameName = (a, b) => String.toLowerCase(a) == String.toLowerCase(b)

/* Whether the viewer may do this now. `Ok` has the command to carry out. */
let check = (poll, command) => {
  let find = placeId => poll.places->Array.find(place => place.id == placeId)
  switch command {
  | Propose({name}) =>
    let name = String.trim(name)
    if name == "" {
      Error(NameMissing)
    } else if String.length(name) > longestName {
      Error(NameTooLong)
    } else if poll.places->Array.some(place => sameName(place.name, name)) {
      Error(AlreadyProposed)
    } else {
      Ok(Propose({name: name}))
    }
  | Vote({placeId}) => find(placeId) == None ? Error(PlaceGone) : Ok(command)
  | Withdraw({placeId}) =>
    switch find(placeId) {
    | None => Error(PlaceGone)
    | Some({proposedBy}) if proposedBy.id != poll.me.id => Error(NotYours)
    | Some({otherVotes}) if otherVotes > 0 => Error(HasVotes)
    | Some(_) => Ok(command)
    }
  }
}

/* The poll once the viewer's vote is on this place, wherever it was. */
let voted = (poll, placeId) =>
  check(poll, Vote({placeId: placeId}))->Result.isOk
    ? {...poll, places: poll.places->Array.map(place => {...place, hasMyVote: place.id == placeId})}
    : poll
