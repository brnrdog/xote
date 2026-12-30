/* The parts of the kit that decide what is written, and when. No DOM. */

open Testing.Test

type row = {id: string, n: int}

test("equal parts keep their identity, wherever they moved to", () => {
  let a = {id: "a", n: 1}
  let b = {id: "b", n: 1}
  let before = {"rows": [a, b], "me": {id: "x", n: 0}}
  let copy = {"rows": [{id: "a", n: 1}, {id: "b", n: 1}], "me": {id: "x", n: 0}}
  equal(Reuse.equalParts(before, copy) === before, true)
  let after = Reuse.equalParts(
    before,
    {"rows": [{id: "c", n: 1}, {id: "a", n: 1}, {id: "b", n: 2}], "me": {id: "x", n: 0}},
  )
  equal(after["rows"][1]->Option.getOrThrow === a, true)
  equal(after["rows"][2], Some({id: "b", n: 2}))
  equal(after["me"] === before["me"], true)
})

type data = {who: option<string>, n: int}

test("a condition closes before the text inside it sees the new data", () => {
  let page = Page.make({who: Some("Ada"), n: 0}, Connection.onServer())
  let seen = []
  let isOpen = page->Page.select(data => data.who != None)
  Effect.run(() => {
    let inner = Signal.get(isOpen)
      ? Some(
          Effect.runWithDisposer(() => {
            seen->Array.push(Signal.get(page.data).who->Option.getOrThrow)
            None
          }),
        )
      : None
    Some(() => inner->Option.forEach(effect => effect.dispose()))
  })
  Page.commit([page->Page.answered({who: None, n: 1})])
  equal(seen, ["Ada"])
  equal(Signal.peek(page.data), {who: None, n: 1})
})

test("a select is written only when its value differs", () => {
  let page = Page.make({who: Some("Ada"), n: 0}, Connection.onServer())
  let runs = ref(0)
  let who = page->Page.select(data => data.who)
  Effect.run(() => {
    let _ = Signal.get(who)
    runs := runs.contents + 1
    None
  })
  Page.commit([page->Page.answered({who: Some("Ada"), n: 1})])
  equal(runs.contents, 1)
})

let commands = Commands.make(~context="test", ~command=Codec.int, ~error=Codec.string)
/* A connection whose replies the test gives by hand. */
let byHand = () => {
  let replies = []
  let connection: Connection.t = {
    ...Connection.onServer(),
    send: (~context as _, _) => Promise.make((resolve, _) => replies->Array.push(resolve)),
  }
  (connection, replies)
}

testAsync("an assumption shows at once, survives a push and goes with a refusal", async () => {
  let (connection, replies) = byHand()
  let page = Page.make({who: None, n: 0}, connection)
  let action = page->Page.action(commands)
  action.run(1, ~assume=data => {...data, who: Some("Ada")})
  equal(Signal.peek(page.data), {who: Some("Ada"), n: 0})
  equal(Signal.peek(action.state), Sending)
  action.run(1)
  equal(Array.length(replies), 1)

  Page.commit([page->Page.answered({who: None, n: 1})])
  equal(Signal.peek(page.data), {who: Some("Ada"), n: 1})

  (replies[0]->Option.getOrThrow)((Connection.Refused(String("no")), None))
  await Promise.resolve()
  await Promise.resolve()
  equal(Signal.peek(page.data), {who: None, n: 1})
  equal(Signal.peek(action.state), Refused("no"))
})

let name = Query.make(~name="name", ~input=Codec.string, ~output=Codec.string)

test("needs are a value, and a question asked twice is sent once", () => {
  let needs = Needs.both(Needs.ask(name, "a"), Needs.both(Needs.ask(name, "b"), Needs.ask(name, "a")))
  equal(needs.questions, [{query: "name", input: String("a")}, {query: "name", input: String("b")}])
  let answers = Answers.fromArray([
    ({query: "name", input: String("a")}, Ok(JSON.String("A"))),
    ({query: "name", input: String("b")}, Ok(JSON.String("B"))),
  ])
  equal(needs.read(answers), Ok(("A", ("B", "A"))))
  let denied = Answers.fromArray([({query: "name", input: String("a")}, Error(Denied.NotFound))])
  equal(Needs.ask(name, "a").read(denied), Error(Denied.NotFound))
})

let check = (codec: Codec.t<'a>, values) =>
  roundTrip(~encode=codec.encode, ~decode=codec.decode, values)

test("what the kit's URLs say survives the trip", () => {
  let revision: Wire.revision = {process: "p", number: 3}
  let answers = Answers.fromArray([
    ({query: "a", input: Null}, Ok(JSON.Number(1.))),
    ({query: "b", input: Null}, Error(Denied.Failed("ref"))),
    ({query: "c", input: Null}, Error(Denied.NotSignedIn)),
    ({query: "d", input: Null}, Error(Denied.Forbidden)),
  ])
  let shown: Wire.answered = {revision, answers}
  check(Wire.page, [{stamp: "s", shown}])
  check(Wire.stale, [Build, Viewer])
  check(Wire.request, [{stamp: "s", context: "c", command: Null, questions: [{query: "a", input: Null}]}])
  check(
    Wire.reply,
    [Wire.Done, Refused(String("x")), Denied(NotFound), Stale(Build), Crashed("ref")]->Array.map((
      result
    ): Wire.reply => {result, shown: result == Done ? Some(shown) : None}),
  )
})
