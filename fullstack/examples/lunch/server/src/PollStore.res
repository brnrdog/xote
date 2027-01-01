/* The places and votes of each day. */

open LiveServer
module Poll = LunchApp.Poll

/* The primary key of `votes` is what gives everybody one vote a day. */
let migrations = [
  `CREATE TABLE places (
     position INTEGER PRIMARY KEY,
     id TEXT NOT NULL UNIQUE,
     day TEXT NOT NULL,
     name TEXT NOT NULL,
     proposer_id TEXT NOT NULL REFERENCES people (id)
   );
   CREATE TABLE votes (
     day TEXT NOT NULL,
     person_id TEXT NOT NULL REFERENCES people (id),
     place_id TEXT NOT NULL REFERENCES places (id),
     PRIMARY KEY (day, person_id)
   )`,
]

let migrate = db => db->Sqlite.migrate(~context="lunch", migrations)

let placeOfRow = (row): Poll.place =>
  switch row {
  | dict{
      "id": JSON.String(id),
      "name": JSON.String(name),
      "proposer_id": JSON.String(proposerId),
      "proposer_name": JSON.String(proposerName),
      "other_votes": JSON.Number(otherVotes),
      "my_votes": JSON.Number(myVotes),
    } => {
      id,
      name,
      proposedBy: {id: proposerId, name: proposerName},
      otherVotes: Float.toInt(otherVotes),
      hasMyVote: myVotes > 0.,
    }
  | _ => JsError.throwWithMessage("A row of `places` has a missing column or a wrong type.")
  }

let read = (db, ~me: Poll.person, ~day): Poll.t => {
  me,
  day,
  places: db
  ->Sqlite.rows(
    `SELECT places.id, places.name, proposer_id, people.name AS proposer_name,
       (SELECT count(*) FROM votes WHERE place_id = places.id AND person_id <> ?1) AS other_votes,
       (SELECT count(*) FROM votes WHERE place_id = places.id AND person_id = ?1) AS my_votes
     FROM places JOIN people ON people.id = proposer_id
     WHERE day = ?2
     ORDER BY position`,
    [String(me.id), String(day)],
  )
  ->Array.map(placeOfRow),
}

@module("node:crypto") external randomUUID: unit => string = "randomUUID"

/* Checks and writes in one transaction, so that nobody votes in between. */
let carryOut = (db, ~me: Poll.person, ~day, command) =>
  db->Sqlite.transaction(() =>
    db
    ->read(~me, ~day)
    ->Poll.check(command)
    ->Result.map(command =>
      switch command {
      | Propose({name}) =>
        db->Sqlite.write(
          "INSERT INTO places (id, day, name, proposer_id) VALUES (?, ?, ?, ?)",
          [String(randomUUID()), String(day), String(name), String(me.id)],
        )
      | Vote({placeId}) =>
        db->Sqlite.write(
          `INSERT INTO votes (day, person_id, place_id) VALUES (?, ?, ?)
           ON CONFLICT (day, person_id) DO UPDATE SET place_id = excluded.place_id`,
          [String(day), String(me.id), String(placeId)],
        )
      | Withdraw({placeId}) =>
        /* The only vote it can have is the proposer's own. */
        db->Sqlite.write("DELETE FROM votes WHERE place_id = ?", [String(placeId)])
        db->Sqlite.write("DELETE FROM places WHERE id = ?", [String(placeId)])
      }
    )
  )
