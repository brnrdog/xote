/* A screen with the stream that keeps it up to date. */
type open_ = {
  key: string,
  questions: array<Answers.question>,
  mutable opened: option<Screen.opened>,
  /* Called with the first answers, while there is nothing to show them in. */
  mutable onFirst: Answers.t => unit,
  mutable revision: option<Wire.revision>,
  mutable source: option<Browser.Source.t>,
  mutable left: bool,
}

type link = Live | Offline | Outdated

type t = {
  app: App.t,
  stamp: string,
  link: Signal.t<link>,
  status: Signal.t<Page.status>,
  /* The screen on show, and the one being fetched to replace it. */
  mutable showing: option<open_>,
  mutable next: option<open_>,
  mutable lastKey: int,
  mutable replace: App.shown => unit,
}

let stopStream = open_ => {
  open_.source->Option.forEach(Browser.Source.close)
  open_.source = None
}

let leave = open_ => {
  open_.left = true
  stopStream(open_)
}

/* Answers may arrive out of order: by stream and in the reply to a command. */
let isNewer = (open_, revision: Wire.revision) =>
  switch open_.revision {
  | Some(shown) => shown.process != revision.process || revision.number >= shown.number
  | None => true
  }

let stale = (client, what: Wire.stale) =>
  switch what {
  /* Someone else is signed in now: nothing of this page may stay on show. */
  | Viewer => Browser.reload()
  | Build => Signal.set(client.link, Outdated)
  }

let rec connection = (client, open_): Connection.t => {
  status: client.status,
  show: answers => show(client, open_, answers),
  send: async (~context, command) => {
    let body = Codec.print(
      Wire.request,
      {stamp: client.stamp, context, command, questions: open_.questions},
    )
    let reply = switch await Browser.post(Wire.command, body) {
    | text => Codec.parse(Wire.reply, text)
    | exception _ => None
    }
    let outcome: Connection.outcome = switch reply {
    | None => Unsent(Unreachable)
    | Some({result: Done}) => Done
    | Some({result: Refused(error)}) => Refused(error)
    | Some({result: Denied(denied)}) => Unsent(Denied(denied))
    | Some({result: Crashed(reference)}) => Unsent(Crashed(reference))
    | Some({result: Stale(what)}) =>
      stale(client, what)
      Unsent(Outdated)
    }
    let answers = switch reply {
    | Some({shown: Some({revision, answers})}) if !open_.left && isNewer(open_, revision) =>
      open_.revision = Some(revision)
      Some(answers)
    | _ => None
    }
    (outcome, answers)
  },
}

and show = (client, open_, answers) =>
  switch open_.opened {
  | None => ()
  | Some(opened) =>
    switch Screen.show(opened, answers) {
    | Ok() => Browser.setTitle(Screen.title(opened))
    /* A fault on the server. What is shown stays, and so does what was typed. */
    | Error(Failed(_)) =>
      Signal.set(client.link, Offline)
      startAgain(client, open_)
    | Error(denied) => client.replace(deny(client, open_, denied))
    }
  }

/* The stream of a screen in place of the one it had, in two seconds. */
and startAgain = (client, open_) => {
  stopStream(open_)
  Browser.setTimeout(() =>
    if !open_.left && open_.source == None && !Browser.hidden {
      startStream(client, open_)
    }
  , 2000)
}

/* Nothing keeps such a screen up to date: it says so and links onwards. */
and deny = (client, open_, denied): App.shown => {
  leave(open_)
  if denied == Denied.NotSignedIn {
    Browser.assign(client.app.signIn(Signal.peek(Router.location())))
  }
  let opened = client.app->App.denied(denied, connection(client, open_))
  open_.opened = Some(opened)
  {key: open_.key ++ "-denied", opened}
}

and startStream = (client, open_) =>
  if open_.questions != [] {
    let questions = encodeURIComponent(Codec.print(Wire.questions, open_.questions))
    let source = Browser.Source.make(
      `${Wire.live}?stamp=${encodeURIComponent(client.stamp)}&questions=${questions}`,
    )
    open_.source = Some(source)
    source->Browser.Source.on("answers", ({data}) =>
      switch Codec.parse(Wire.answered, data) {
      | Some({revision, answers}) =>
        if Signal.peek(client.link) == Offline {
          Signal.set(client.link, Live)
        }
        if isNewer(open_, revision) {
          open_.revision = Some(revision)
          switch open_.opened {
          | Some(_) => show(client, open_, answers)
          | None => open_.onFirst(answers)
          }
        }
      | None => Console.error("A message of the stream does not decode. It was: " ++ data)
      }
    )
    source->Browser.Source.on("stale", ({data}) => {
      stopStream(open_)
      Codec.parse(Wire.stale, data)->Option.forEach(what => stale(client, what))
    })
    source->Browser.Source.onError(() => {
      if Signal.peek(client.link) == Live {
        Signal.set(client.link, Offline)
      }
      /* The browser retries a lost connection. After any other response than a
         200, as from a proxy during a deploy, it gives up. */
      if Browser.Source.readyState(source) == Browser.Source.closed {
        startAgain(client, open_)
      }
    })
  }

let openWith = (client, open_, screen: Screen.t, answers): App.shown =>
  switch screen.open_(answers, connection(client, open_)) {
  | Ok(opened) =>
    open_.opened = Some(opened)
    {key: open_.key, opened}
  | Error(denied) => deny(client, open_, denied)
  }

let newOpen = (client, questions) => {
  client.lastKey = client.lastKey + 1
  {
    key: Int.toString(client.lastKey),
    questions,
    opened: None,
    onFirst: _ => (),
    revision: None,
    source: None,
    left: false,
  }
}

/* Fetches the screen of a location. Never rejects: without a connection it stays
   pending, and the previous screen stays on show. */
let openLocation = (client, location): promise<App.shown> => {
  client.next->Option.forEach(leave)
  client.next = None
  if Signal.peek(client.link) == Outdated {
    Browser.reload()
  }
  let enter = open_ => {
    client.showing->Option.forEach(leave)
    client.showing = Some(open_)
    client.next = None
  }
  switch client.app->App.screen(location) {
  | Error(error) =>
    Console.error2("The app's `screen` function threw.", error)
    let open_ = newOpen(client, [])
    enter(open_)
    Promise.resolve(deny(client, open_, Failed("this browser")))
  | Ok(screen) if screen.questions == [] =>
    let open_ = newOpen(client, [])
    enter(open_)
    Promise.resolve(openWith(client, open_, screen, Answers.empty))
  | Ok(screen) =>
    let open_ = newOpen(client, screen.questions)
    client.next = Some(open_)
    Promise.make((resolve, _) => {
      open_.onFirst = answers => {
        enter(open_)
        resolve(openWith(client, open_, screen, answers))
      }
      startStream(client, open_)
    })
  }
}

let readPage = () =>
  switch Browser.textOf(Wire.pageId)->Option.flatMap(text => Codec.parse(Wire.page, text)) {
  | Some(page) => page
  | None =>
    JsError.throwWithMessage(
      `No page data in the element "${Wire.pageId}". The app's document has to include the \`data\` it is given.`,
    )
  }

let start = (app, ~rootId) => {
  Router.init()
  let {stamp, shown} = readPage()
  let link = Signal.make(Live)
  let current: ref<option<Signal.t<App.shown>>> = ref(None)
  let status = Computed.make(() =>
    switch Signal.get(link) {
    | Offline => Page.Offline
    | Outdated => Outdated
    | Live =>
      switch current.contents {
      | Some(current) if Async.isPending(() => Signal.get(current)) => Loading
      | _ => Settled
      }
    }
  )
  let client = {
    app,
    stamp,
    link,
    status,
    showing: None,
    next: None,
    lastKey: 0,
    replace: _ => (),
  }

  /* The screen the server rendered, made again from the same answers and under
     the same key. */
  let first = {
    let location = Signal.peek(Router.location())
    switch app->App.screen(location) {
    | Ok(screen) =>
      let open_ = newOpen(client, screen.questions)
      open_.revision = Some(shown.revision)
      client.showing = Some(open_)
      openWith(client, open_, screen, shown.answers)
    | Error(_) => deny(client, newOpen(client, []), Failed("this page"))
    }
  }
  let first = {...first, key: "1"}

  /* The open screen is an async value over the location. The previous one stays
     while the next is fetched, and only the latest location settles. The first
     run has its value already, and `mutate` makes it readable at once. */
  let seed = ref(Some(first))
  let screen = Async.make(() => {
    let location = Signal.get(Router.location())
    switch seed.contents {
    | Some(first) =>
      seed := None
      Promise.resolve(first)
    | None => Signal.untrack(() => openLocation(client, location))
    }
  })
  Async.mutate(screen, first)
  current := Some(screen)
  client.replace = shown => Async.mutate(screen, shown)

  let shown = Computed.make(() => [Signal.get(screen)])
  Hydration.hydrateById(() => App.root(shown), rootId)

  /* It follows the same signal as the root and was made later, so it runs when
     the new screen is in the document. */
  Effect.run(() => {
    Signal.get(shown)->Array.forEach(({key, opened}) => {
      Browser.setTitle(Screen.title(opened))
      if key != first.key {
        Browser.focusFirstChild(rootId)
      }
    })
    None
  })

  let watch = open_ =>
    if !open_.left && open_.source == None && !Browser.hidden {
      startStream(client, open_)
    }
  client.showing->Option.forEach(watch)

  /* A browser allows a server six connections over HTTP/1.1, for all its tabs
     together. A hidden tab gives its own back. */
  Browser.onDocument("visibilitychange", () =>
    [client.showing, client.next]->Array.forEach(open_ =>
      open_->Option.forEach(Browser.hidden ? stopStream : watch)
    )
  )
}
