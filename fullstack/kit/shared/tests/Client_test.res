/* `Client` with a browser made by hand. No DOM. */

open Testing.Test

type stream = {url: string, listeners: Browser.listeners, mutable isOpen: bool}

type tab = {
  client: Client.t,
  streams: array<stream>,
  posts: array<string => unit>,
  timers: array<unit => unit>,
  visited: array<string>,
  /* What the tab was called, one after the other. */
  titles: array<string>,
  /* The page of the last screen that was made, to send commands with. */
  page: ref<option<Page.t<string>>>,
  goTo: string => unit,
  hide: bool => unit,
  leaving: unit => unit,
}

let echo = {Query.name: "echo", input: Codec.string, output: Codec.string}
let commands = {Commands.context: "test", command: Codec.string, error: Codec.string}

let answered = (~number, ~path, answer): Wire.answered => {
  revision: {process: "p", number},
  answers: Answers.fromArray([({query: "echo", input: String(path)}, answer)]),
}

let open_ = (~path="/a", ~shown=answered(~number=1, ~path, Ok(String("first")))) => {
  let streams = []
  let posts = []
  let timers = []
  let visited = []
  let titles = []
  let isHidden = ref(false)
  let onVisibility = ref(() => ())
  let onLeaving = ref(() => ())
  let page = ref(None)
  let browser: Browser.t = {
    listen: (url, listeners) => {
      let stream = {url, listeners, isOpen: true}
      streams->Array.push(stream)
      () => stream.isOpen = false
    },
    post: (_, _) => Promise.make((resolve, _) => posts->Array.push(resolve)),
    after: (~seconds as _, fn) => timers->Array.push(fn),
    isHidden: () => isHidden.contents,
    onVisibilityChange: fn => onVisibility := fn,
    onLeaving: fn => onLeaving := fn,
    setTitle: title => titles->Array.push(title),
    assign: url => visited->Array.push(url),
    reload: () => visited->Array.push("reload"),
  }
  let app: App.t = {
    screen: ({pathname}) =>
      Screen.make(~title=data => data, ~needs=Needs.ask(echo, pathname), ~view=made => {
        page := Some(made)
        View.null()
      }),
    denied: denied =>
      Screen.make(
        ~title=_ => "denied " ++ Codec.print(Denied.codec, denied),
        ~needs=Needs.none,
        ~view=_ => View.null(),
      ),
    signIn: _ => "/sign-in",
  }
  let at = pathname => {Router.pathname, search: "", hash: ""}
  let location = Signal.make(at(path))
  let client = Client.make(app, ~browser, ~location, {stamp: "s", answered: shown})
  /* What the root of a page does: it follows the screen, and renders it. */
  Effect.run(() => {
    let {opened} = Signal.get(Client.shown(client))
    Signal.untrack(() => SSR.renderToString(() => Screen.node(opened)))->ignore
    None
  })
  {
    client,
    streams,
    posts,
    timers,
    visited,
    titles,
    page,
    goTo: path => {
      let (path, hash) = switch path->String.split("#") {
      | [path, hash] => (path, "#" ++ hash)
      | _ => (path, "")
      }
      Signal.set(location, {...at(path), hash})
    },
    hide: hidden => {
      isHidden := hidden
      onVisibility.contents()
    },
    leaving: () => onLeaving.contents(),
  }
}

let settle = async () =>
  for _ in 1 to 10 {
    await Promise.resolve()
  }
let title = tab => Screen.title(Signal.peek(Client.shown(tab.client)).opened)
let status = tab => Signal.peek(Client.status(tab.client))
let push = (stream, answered) => stream.listeners.answers(Codec.print(Wire.answered, answered))
let stream = (tab, index) => tab.streams[index]->Option.getOrThrow
let openStreams = tab =>
  tab.streams
  ->Array.filter(({isOpen}) => isOpen)
  ->Array.map(({url}) => url->decodeURIComponent->String.split(`"input":"`)->Array.getUnsafe(1)->String.slice(~start=0, ~end=2))

testAsync("the page's own answers are shown at once, then the newest and never an older one", async () => {
  let tab = open_()
  equal((title(tab), status(tab), openStreams(tab)), ("first", Settled, ["/a"]))
  let send = (number, text) =>
    tab->stream(0)->push(answered(~number, ~path="/a", Ok(String(text))))
  send(3, "third")
  send(2, "second")
  equal(title(tab), "third")
  /* A server that was started again counts from the beginning. */
  tab->stream(0)->push({
    ...answered(~number=0, ~path="/a", Ok(String("restarted"))),
    revision: {process: "q", number: 0},
  })
  equal(title(tab), "restarted")
})

testAsync("the old screen stays while the next loads, and only the last one asked for is shown", async () => {
  let tab = open_()
  tab.goTo("/b")
  equal((title(tab), status(tab), openStreams(tab)), ("first", Loading, ["/a", "/b"]))
  tab.goTo("/c")
  equal(openStreams(tab), ["/a", "/c"])
  tab->stream(1)->push(answered(~number=1, ~path="/b", Ok(String("b"))))
  await settle()
  equal((title(tab), status(tab)), ("first", Loading))
  tab->stream(2)->push(answered(~number=1, ~path="/c", Ok(String("c"))))
  await settle()
  equal((title(tab), status(tab), openStreams(tab)), ("c", Settled, ["/c"]))
})

testAsync("a hash, or a link to the same address, opens nothing", async () => {
  let tab = open_()
  let before = Signal.peek(Client.shown(tab.client))
  tab.goTo("/a#x")
  tab.goTo("/a")
  await settle()
  equal(Signal.peek(Client.shown(tab.client)) === before, true)
  equal((Array.length(tab.streams), status(tab)), (1, Settled))
})

testAsync("a fault in a push keeps the screen and asks again", async () => {
  let tab = open_()
  tab->stream(0)->push(answered(~number=2, ~path="/a", Error(Denied.Failed("ref"))))
  equal((title(tab), status(tab), openStreams(tab)), ("first", Offline, []))
  tab.timers->Array.forEach(run => run())
  tab->stream(1)->push(answered(~number=2, ~path="/a", Ok(String("second"))))
  equal((title(tab), status(tab)), ("second", Settled))
})

testAsync("a denied push replaces the screen, but not the one that is loading", async () => {
  let denied = answered(~number=2, ~path="/a", Error(Denied.NotFound))
  let tab = open_()
  tab->stream(0)->push(denied)
  await settle()
  equal((title(tab), openStreams(tab)), (`denied "notFound"`, []))

  let tab = open_()
  tab.goTo("/b")
  tab->stream(0)->push(denied)
  await settle()
  equal((title(tab), status(tab), openStreams(tab)), ("first", Loading, ["/b"]))
  tab->stream(1)->push(answered(~number=2, ~path="/b", Ok(String("b"))))
  await settle()
  equal((title(tab), status(tab)), ("b", Settled))
})

testAsync("a hidden tab has no stream, and neither has one that is being left", async () => {
  let tab = open_()
  tab.goTo("/b")
  tab.hide(true)
  equal(openStreams(tab), [])
  tab.hide(false)
  equal(openStreams(tab), ["/a", "/b"])
  tab.leaving()
  equal(openStreams(tab), [])
  tab.timers->Array.forEach(run => run())
  equal(openStreams(tab), ["/a", "/b"])
})

testAsync("a lost stream is opened again only when the browser gives up", async () => {
  let tab = open_()
  (tab->stream(0)).listeners.lost(~isOver=false)
  equal((status(tab), Array.length(tab.timers)), (Offline, 0))
  (tab->stream(0)).listeners.lost(~isOver=true)
  tab.timers->Array.forEach(run => run())
  equal(Array.length(tab.streams), 2)
})

testAsync("after a deploy the page says so, and the next screen is a page load", async () => {
  let tab = open_()
  (tab->stream(0)).listeners.stale(Codec.print(Wire.stale, Build))
  equal((status(tab), openStreams(tab), tab.visited), (Outdated, [], []))
  tab.goTo("/b")
  equal(tab.visited, ["reload"])
  let tab = open_()
  (tab->stream(0)).listeners.stale(Codec.print(Wire.stale, Viewer))
  equal(tab.visited, ["reload"])
})

testAsync("a navigation that is first to hear of a deploy becomes a page load", async () => {
  let tab = open_()
  tab.goTo("/b")
  (tab->stream(1)).listeners.stale(Codec.print(Wire.stale, Build))
  equal(tab.visited, ["reload"])
})

testAsync("while a query keeps failing the status stays the same", async () => {
  let tab = open_()
  let seen = []
  Effect.run(() => {
    seen->Array.push(Signal.get(Client.status(tab.client)))
    None
  })
  for round in 0 to 2 {
    tab->stream(round)->push(answered(~number=2, ~path="/a", Error(Denied.Failed("ref"))))
    tab.timers[round]->Option.forEach(run => run())
  }
  equal(seen, [Settled, Offline])
})

testAsync("a command that cannot be encoded leaves the button as it was", async () => {
  let tab = open_()
  let action =
    (tab.page.contents->Option.getOrThrow)->Page.action({
      ...commands,
      command: {...Codec.string, encode: _ => JsError.throwWithMessage("bug")},
    })
  let threw = switch action.run("x") {
  | () => false
  | exception _ => true
  }
  equal((threw, Signal.peek(action.state)), (true, Idle))
})

let act = tab => (tab.page.contents->Option.getOrThrow)->Page.action(commands)
let reply = async (tab, result, shown) => {
  (tab.posts[0]->Option.getOrThrow)(Codec.print(Wire.reply, {result, answered: shown}))
  await settle()
}

testAsync("a reply shows its answers, unless the screen has been left", async () => {
  let shown = Some(answered(~number=2, ~path="/a", Ok(JSON.String("second"))))
  let tab = open_()
  let action = act(tab)
  action.run("x")
  await tab->reply(Done, shown)
  equal((Signal.peek(action.state), title(tab)), (Done, "second"))

  let tab = open_()
  let action = act(tab)
  action.run("x")
  tab.goTo("/b")
  tab->stream(1)->push(answered(~number=1, ~path="/b", Ok(String("b"))))
  await settle()
  await tab->reply(Done, shown)
  equal((Signal.peek(action.state), title(tab)), (Done, "b"))
  /* It was not written to the screen that is gone, nor to the tab's title. */
  equal(tab.titles, [])
})

testAsync("a refused assumption goes, even when the reply cannot be shown", async () => {
  let failed = answered(~number=2, ~path="/a", Error(Denied.Failed("ref")))
  let older = answered(~number=0, ~path="/a", Ok(JSON.String("older")))
  let refusedWith = async shown => {
    let tab = open_()
    let action = act(tab)
    action.run("x", ~assume=_ => "assumed")
    equal(title(tab), "assumed")
    await tab->reply(Refused(String("no")), shown)
    equal((Signal.peek(action.state), title(tab)), (Refused("no"), "first"))
  }
  await refusedWith(Some(failed))
  await refusedWith(Some(older))
  await refusedWith(None)
})

testAsync("without a reply, nobody claims to know what happened", async () => {
  let tab = open_()
  let action = act(tab)
  action.run("x")
  (tab.posts[0]->Option.getOrThrow)("<html>Bad gateway</html>")
  await settle()
  equal(Signal.peek(action.state), NotDone(Unreachable))
})

testAsync("`onDone` is for whoever is still there", async () => {
  let done = ref(0)
  let sent = leave => {
    let tab = open_()
    act(tab).run("x", ~onDone=() => done := done.contents + 1)
    leave(tab)
    tab->reply(Done, None)
  }
  await sent(_ => ())
  equal(done.contents, 1)
  /* Asked for another screen, which is still on its way. */
  await sent(tab => tab.goTo("/b"))
  equal(done.contents, 1)
  let tab = open_()
  act(tab).run("x", ~onDone=() => done := done.contents + 1)
  tab.goTo("/b")
  tab->stream(1)->push(answered(~number=1, ~path="/b", Ok(String("b"))))
  await settle()
  await tab->reply(Done, None)
  equal(done.contents, 1)
})

testAsync("going back before the next screen is there keeps the old one as it was", async () => {
  let tab = open_()
  let before = Signal.peek(Client.shown(tab.client))
  tab.goTo("/b")
  tab.goTo("/a")
  await settle()
  equal(Signal.peek(Client.shown(tab.client)) === before, true)
  equal((status(tab), openStreams(tab)), (Settled, ["/a"]))
  /* It is still kept up to date, and the next screen can still be opened. */
  tab->stream(0)->push(answered(~number=2, ~path="/a", Ok(String("second"))))
  equal(title(tab), "second")
  tab.goTo("/b")
  tab->stream(2)->push(answered(~number=2, ~path="/b", Ok(String("b"))))
  await settle()
  equal((title(tab), openStreams(tab)), ("b", ["/b"]))
})

test("a visitor is sent to sign in, but not from the sign-in screen itself", () => {
  let denied = (path): Wire.answered => answered(~number=1, ~path, Error(NotSignedIn))
  equal(open_(~path="/a", ~shown=denied("/a")).visited, ["/sign-in"])
  equal(open_(~path="/sign-in", ~shown=denied("/sign-in")).visited, [])
})
