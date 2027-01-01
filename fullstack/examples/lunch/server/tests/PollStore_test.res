open Testing.Test
module Poll = LunchApp.Poll

let ada = Demo.ada
let ben = Demo.ben
let day = "2026-12-31"

let open_ = () => {
  let db = LiveServer.Sqlite.open_(":memory:")
  let _ = People.make(db)
  PollStore.migrate(db)
  Demo.people(db)
  db
}
let does = (db, me, command) => db->PollStore.carryOut(~me, ~day, command)
let propose = (db, me, name) => equal(db->does(me, Propose({name: name})), Ok())
let id = (db, name) =>
  (db->PollStore.read(~me=ada, ~day)).places
  ->Array.find(place => place.name == name)
  ->Option.mapOr("gone", place => place.id)
let seen = (db, me) =>
  (db->PollStore.read(~me, ~day)).places->Array.map(place => (
    place.name,
    place.proposedBy.name,
    place.otherVotes,
    place.hasMyVote,
  ))

test("a vote counts once, moves, and only its owner sees whose it is", () => {
  let db = open_()
  db->propose(ada, "Pizza")
  db->propose(ben, "Sushi")
  equal(db->does(ada, Vote({placeId: db->id("Pizza")})), Ok())
  equal(db->does(ben, Vote({placeId: db->id("Pizza")})), Ok())
  equal(db->does(ben, Vote({placeId: db->id("Pizza")})), Ok())
  equal(db->seen(ada), [("Pizza", "Ada", 1, true), ("Sushi", "Ben", 0, false)])
  equal(db->does(ada, Vote({placeId: db->id("Sushi")})), Ok())
  equal(db->seen(ada), [("Pizza", "Ada", 1, false), ("Sushi", "Ben", 0, true)])
  equal(db->seen(ben), [("Pizza", "Ada", 0, true), ("Sushi", "Ben", 1, false)])
})

test("withdrawing takes the proposer's own vote along, and nobody else's", () => {
  let db = open_()
  db->propose(ada, "Pizza")
  let pizza = db->id("Pizza")
  equal(db->does(ben, Vote({placeId: pizza})), Ok())
  equal(db->does(ada, Withdraw({placeId: pizza})), Error(HasVotes))
  equal(db->does(ben, Withdraw({placeId: pizza})), Error(NotYours))
  db->propose(ben, "Sushi")
  equal(db->does(ben, Vote({placeId: db->id("Sushi")})), Ok())
  equal(db->does(ada, Vote({placeId: pizza})), Ok())
  equal(db->does(ada, Withdraw({placeId: pizza})), Ok())
  equal(db->seen(ada), [("Sushi", "Ben", 1, false)])
  equal(db->does(ada, Vote({placeId: pizza})), Error(PlaceGone))
})

test("the next day starts empty, and yesterday's places are closed", () => {
  let db = open_()
  db->propose(ada, "Pizza")
  let pizza = db->id("Pizza")
  let day = "2027-01-01"
  equal((db->PollStore.read(~me=ada, ~day)).places, [])
  equal(db->PollStore.carryOut(~me=ada, ~day, Vote({placeId: pizza})), Error(PlaceGone))
  equal(db->PollStore.carryOut(~me=ada, ~day, Propose({name: "Pizza"})), Ok())
})

test("the demo's places come once a day, and a withdrawn one stays away", () => {
  let db = open_()
  let names = day => (db->PollStore.read(~me=ada, ~day)).places->Array.map(place => place.name)
  Demo.places(db, ~day)
  equal(names(day), ["Noodle bar", "Taco truck"])
  equal(db->does(ada, Withdraw({placeId: db->id("Noodle bar")})), Ok())
  Demo.places(db, ~day)
  equal(names(day), ["Taco truck"])
  Demo.places(db, ~day="2027-01-01")
  equal(names("2027-01-01"), ["Noodle bar", "Taco truck"])
})
