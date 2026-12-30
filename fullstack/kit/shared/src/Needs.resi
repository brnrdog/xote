/***
What a screen needs to know, as a value. It lists its questions without asking
them, so a test can compare them and the server can answer all of them at once.

```rescript
let needs = Needs.both(Needs.ask(Api.ticket, id), Needs.ask(Api.desk, ()))
```

One need cannot depend on the answer to another. Where it would, make one query
of the two: the server can look both up without a round trip.
*/
type t<'a> = {
  questions: array<Answers.question>,
  /** Finds and decodes the answers. `Error` is the first one that was denied. */
  read: Answers.t => result<'a, Denied.t>,
}

let none: t<unit>
let ask: (Query.t<'input, 'output>, 'input) => t<'output>

/** Both, side by side. A question that both ask is sent once. */
let both: (t<'a>, t<'b>) => t<('a, 'b)>
let map: (t<'a>, 'a => 'b) => t<'b>
