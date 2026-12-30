/* `Client` with a browser made by hand. No DOM. */

open Testing.Test

type stream = {url: string, listeners: Browser.listeners, mutable isOpen: bool}

type desk = {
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

let echo = Query.make(~name="echo", ~input=Codec.string, ~output=Codec.string)
let commands = Commands.make(~context="test", ~command=Codec.string, ~error=Codec.string)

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
  let client = Client.make(app, ~browser, ~location, {stamp: "s", shown})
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
let title = desk => Screen.title(Signal.peek(Client.shown(desk.client)).opened)
let status = desk => Signal.peek(Client.status(desk.client))
let push = (stream, answered) => stream.listeners.answers(Codec.print(Wire.answered, answered))
let stream = (desk, index) => desk.streams[index]->Option.getOrThrow
let openStreams = desk =>
  desk.streams
  ->Array.filter(({isOpen}) => isOpen)
  ->Array.map(({url}) => url->decodeURIComponent->String.split(`"input":"`)->Array.getUnsafe(1)->String.slice(~start=0, ~end=2))

testAsync("the page's own answers are shown at once, then the newest and never an older one", async () => {
  let desk = open_()
  equal((title(desk), status(desk), openStreams(desk)), ("first", Settled, ["/a"]))
  let send = (number, text) =>
    desk->stream(0)->push(answered(~number, ~path="/a", Ok(String(text))))
  send(3, "third")
  send(2, "second")
  equal(title(desk), "third")
  /* A server that was started again counts from the beginning. */
  desk->stream(0)->push({
    ...answered(~number=0, ~path="/a", Ok(String("restarted"))),
    revision: {process: "q", number: 0},
  })
  equal(title(desk), "restarted")
})

testAsync("the old screen stays while the next loads, and only the last one asked for is shown", async () => {
  let desk = open_()
  desk.goTo("/b")
  equal((title(desk), status(desk), openStreams(desk)), ("first", Loading, ["/a", "/b"]))
  desk.goTo("/c")
  equal(openStreams(desk), ["/a", "/c"])
  desk->stream(1)->push(answered(~number=1, ~path="/b", Ok(String("b"))))
  await settle()
  equal((title(desk), status(desk)), ("first", Loading))
  desk->stream(2)->push(answered(~number=1, ~path="/c", Ok(String("c"))))
  await settle()
  equal((title(desk), status(desk), openStreams(desk)), ("c", Settled, ["/c"]))
})

testAsync("a hash, or a link to the same address, opens nothing", async () => {
  let desk = open_()
  let before = Signal.peek(Client.shown(desk.client))
  desk.goTo("/a#x")
  desk.goTo("/a")
  await settle()
  equal(Signal.peek(Client.shown(desk.client)) === before, true)
  equal((Array.length(desk.streams), status(desk)), (1, Settled))
})

testAsync("a fault in a push keeps the screen and asks again", async () => {
  let desk = open_()
  desk->stream(0)->push(answered(~number=2, ~path="/a", Error(Denied.Failed("ref"))))
  equal((title(desk), status(desk), openStreams(desk)), ("first", Offline, []))
  desk.timers->Array.forEach(run => run())
  desk->stream(1)->push(answered(~number=2, ~path="/a", Ok(String("second"))))
  equal((title(desk), status(desk)), ("second", Settled))
})

testAsync("a denied push replaces the screen, but not the one that is loading", async () => {
  let denied = answered(~number=2, ~path="/a", Error(Denied.NotFound))
  let desk = open_()
  desk->stream(0)->push(denied)
  await settle()
  equal((title(desk), openStreams(desk)), (`denied "notFound"`, []))

  let desk = open_()
  desk.goTo("/b")
  desk->stream(0)->push(denied)
  await settle()
  equal((title(desk), status(desk), openStreams(desk)), ("first", Loading, ["/b"]))
  desk->stream(1)->push(answered(~number=2, ~path="/b", Ok(String("b"))))
  await settle()
  equal((title(desk), status(desk)), ("b", Settled))
})

testAsync("a hidden tab has no stream, and neither has one that is being left", async () => {
  let desk = open_()
  desk.goTo("/b")
  desk.hide(true)
  equal(openStreams(desk), [])
  desk.hide(false)
  equal(openStreams(desk), ["/a", "/b"])
  desk.leaving()
  equal(openStreams(desk), [])
  desk.timers->Array.forEach(run => run())
  equal(openStreams(desk), ["/a", "/b"])
})

testAsync("a lost stream is opened again only when the browser gives up", async () => {
  let desk = open_()
  (desk->stream(0)).listeners.lost(~isOver=false)
  equal((status(desk), Array.length(desk.timers)), (Offline, 0))
  (desk->stream(0)).listeners.lost(~isOver=true)
  desk.timers->Array.forEach(run => run())
  equal(Array.length(desk.streams), 2)
})

testAsync("after a deploy the page says so, and the next screen is a page load", async () => {
  let desk = open_()
  (desk->stream(0)).listeners.stale(Codec.print(Wire.stale, Build))
  equal((status(desk), openStreams(desk), desk.visited), (Outdated, [], []))
  desk.goTo("/b")
  equal(desk.visited, ["reload"])
  let desk = open_()
  (desk->stream(0)).listeners.stale(Codec.print(Wire.stale, Viewer))
  equal(desk.visited, ["reload"])
})

let act = desk => (desk.page.contents->Option.getOrThrow)->Page.action(commands)
let reply = async (desk, result, shown) => {
  (desk.posts[0]->Option.getOrThrow)(Codec.print(Wire.reply, {result, shown}))
  await settle()
}

testAsync("a reply shows its answers, unless the screen has been left", async () => {
  let shown = Some(answered(~number=2, ~path="/a", Ok(JSON.String("second"))))
  let desk = open_()
  let action = act(desk)
  action.run("x")
  await desk->reply(Done, shown)
  equal((Signal.peek(action.state), title(desk)), (Done, "second"))

  let desk = open_()
  let action = act(desk)
  action.run("x")
  desk.goTo("/b")
  desk->stream(1)->push(answered(~number=1, ~path="/b", Ok(String("b"))))
  await settle()
  await desk->reply(Done, shown)
  equal((Signal.peek(action.state), title(desk)), (Done, "b"))
  /* It was not written to the screen that is gone, nor to the tab's title. */
  equal(desk.titles, [])
})

testAsync("a refused assumption goes, even when the reply cannot be shown", async () => {
  let failed = answered(~number=2, ~path="/a", Error(Denied.Failed("ref")))
  let older = answered(~number=0, ~path="/a", Ok(JSON.String("older")))
  let refusedWith = async shown => {
    let desk = open_()
    let action = act(desk)
    action.run("x", ~assume=_ => "assumed")
    equal(title(desk), "assumed")
    await desk->reply(Refused(String("no")), shown)
    equal((Signal.peek(action.state), title(desk)), (Refused("no"), "first"))
  }
  await refusedWith(Some(failed))
  await refusedWith(Some(older))
  await refusedWith(None)
})

testAsync("without a reply, nobody claims to know what happened", async () => {
  let desk = open_()
  let action = act(desk)
  action.run("x")
  (desk.posts[0]->Option.getOrThrow)("<html>Bad gateway</html>")
  await settle()
  equal(Signal.peek(action.state), Unsent(Unreachable))
})
