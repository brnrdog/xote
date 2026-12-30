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

let commands = {Commands.context: "test", command: Codec.int, error: Codec.string}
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

  (replies[0]->Option.getOrThrow)((Connection.Refused(String("no")), () => false))
  await Promise.resolve()
  await Promise.resolve()
  equal(Signal.peek(page.data), {who: None, n: 1})
  equal(Signal.peek(action.state), Refused("no"))
})

testAsync("an assumption that throws is left out, and the action still settles", async () => {
  let (connection, replies) = byHand()
  let page = Page.make({who: None, n: 0}, connection)
  let action = page->Page.action(commands)
  action.run(1, ~assume=_ => JsError.throwWithMessage("a bug in the app"))
  equal(Signal.peek(page.data), {who: None, n: 0})
  (replies[0]->Option.getOrThrow)((Connection.Done, () => false))
  await Promise.resolve()
  await Promise.resolve()
  equal(Signal.peek(action.state), Done)
})

let name = {Query.name: "name", input: Codec.string, output: Codec.string}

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

test("when one page of a screen is denied, the other keeps its data too", () => {
  let inner = ref(None)
  let outer = ref(None)
  let screen =
    Screen.make(~title=_ => "", ~needs=Needs.ask(name, "inner"), ~view=page => {
      inner := Some(page)
      View.null()
    })->Screen.frame(~needs=Needs.ask(name, "outer"), ~view=(page, content) => {
      outer := Some(page)
      content
    })
  let answers = (first, second) =>
    Answers.fromArray([
      ({query: "name", input: String("outer")}, first),
      ({query: "name", input: String("inner")}, second),
    ])
  let opened =
    screen.open_(answers(Ok(String("1")), Ok(String("1"))), Connection.onServer())->Result.getOrThrow
  let _ = SSR.renderToString(() => Screen.node(opened))
  let shown = () =>
    [outer, inner]->Array.map(page => Signal.peek((page.contents->Option.getOrThrow).data))
  equal(opened->Screen.show(answers(Ok(String("2")), Error(Denied.NotFound))), Error(Denied.NotFound))
  equal(shown(), ["1", "1"])
  /* Nothing of the failed set turns up in the next write either. */
  let page = outer.contents->Option.getOrThrow
  (page->Page.assume(name => name ++ "!"))()
  equal(Signal.peek(page.data), "1!")
})

let check = (codec: Codec.t<'a>, values) =>
  roundTrip(~encode=codec.encode, ~decode=codec.decode, values)

test("what the kit's URLs say survives the trip", () => {
  let revision: Wire.revision = {process: "p", number: 3}
  let answers = Answers.fromArray([
    ({query: "a", input: Null}, Ok(JSON.Number(1.))),
    ({query: "b", input: Null}, Error(Denied.Failed("ref"))),
    ({query: "c", input: Null}, Error(Denied.NotSignedIn)),
    ({query: "d", input: Null}, Error(Denied.NotFound)),
  ])
  let answered: Wire.answered = {revision, answers}
  check(Wire.page, [{stamp: "s", answered}])
  check(Wire.stale, [Build, Viewer])
  check(Wire.request, [{stamp: "s", context: "c", command: Null, questions: [{query: "a", input: Null}]}])
  check(
    Wire.reply,
    [Wire.Done, Refused(String("x")), Denied(NotFound), Stale(Build), Denied(Failed("ref"))]->Array.map((
      result
    ): Wire.reply => {result, answered: result == Done ? Some(answered) : None}),
  )
})
