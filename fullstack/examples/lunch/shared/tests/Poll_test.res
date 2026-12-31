open Testing.Test
open Poll

let ada = {id: "ada", name: "Ada"}
let ben = {id: "ben", name: "Ben"}
let pizza = {id: "p1", name: "Pizza", proposedBy: ada, otherVotes: 0, hasMyVote: true}
let sushi = {id: "p2", name: "Sushi", proposedBy: ben, otherVotes: 2, hasMyVote: false}
let poll = {me: ada, day: "2026-12-31", places: [pizza, sushi]}

test("a proposal needs a name that is short and new", () => {
  let propose = name => poll->check(Propose({name: name}))
  equal(propose("  Tacos "), Ok(Propose({name: "Tacos"})))
  equal(propose("  "), Error(NameMissing))
  equal(propose(String.repeat("x", longestName))->Result.isOk, true)
  equal(propose(String.repeat("x", longestName + 1)), Error(NameTooLong))
  equal(propose("pizza "), Error(AlreadyProposed))
})

test("a place can be withdrawn by its proposer, while nobody else voted for it", () => {
  let withdraw = (poll, placeId) => poll->check(Withdraw({placeId: placeId}))->Result.map(_ => ())
  equal(poll->withdraw("p1"), Ok())
  equal(poll->withdraw("p2"), Error(NotYours))
  equal(poll->withdraw("gone"), Error(PlaceGone))
  equal({...poll, places: [{...pizza, otherVotes: 1}]}->withdraw("p1"), Error(HasVotes))
})

test("voting again moves the vote, and twice is the same as once", () => {
  let moved = poll->voted("p2")
  equal(moved.places->Array.map(votes), [0, 3])
  equal(moved->voted("p2"), moved)
  equal(poll->check(Vote({placeId: "gone"})), Error(PlaceGone))
  equal(poll->voted("gone"), poll)
})

test("everything survives the trip", () => {
  roundTrip(~encode=Api.poll.encode, ~decode=Api.poll.decode, [poll])
  roundTrip(
    ~encode=Api.command.encode,
    ~decode=Api.command.decode,
    [Propose({name: "Tacos"}), Vote({placeId: "p1"}), Withdraw({placeId: "p1"})],
  )
  roundTrip(
    ~encode=Api.error.encode,
    ~decode=Api.error.decode,
    [NameMissing, NameTooLong, AlreadyProposed, PlaceGone, NotYours, HasVotes],
  )
})
