/* Where a screen is between being asked for and being replaced. */
type phase =
  | /* Called with the first answers. */ Fetching(Answers.t => unit)
  | Showing(App.shown)
  /* Left for another screen, or denied. Nothing may write to it any more. */
  | Over

/* A screen with the stream that keeps it up to date. */
type open_ = {
  key: string,
  location: Router.location,
  questions: array<Answers.question>,
  mutable phase: phase,
  mutable revision: option<Wire.revision>,
  mutable close: option<unit => unit>,
}

type t = {
  app: App.t,
  browser: Browser.t,
  stamp: string,
  /* `status` without `Loading`. */
  link: Signal.t<Connection.status>,
  location: Signal.t<Router.location>,
  shown: Signal.t<App.shown>,
  status: Signal.t<Connection.status>,
  /* The screen on show and the one last asked for: the same one, except while
     that is being fetched. */
  mutable showing: open_,
  mutable wanted: open_,
  mutable lastKey: int,
}

let newOpen = (~key, ~location, ~questions, ~revision=?) => {
  key: Int.toString(key),
  location,
  questions,
  phase: Over,
  revision,
  close: None,
}

let isOver = open_ =>
  switch open_.phase {
  | Over => true
  | Fetching(_) | Showing(_) => false
  }

let stopStream = open_ => {
  open_.close->Option.forEach(close => close())
  open_.close = None
}

let leave = open_ => {
  open_.phase = Over
  stopStream(open_)
}

/* Answers may arrive out of order: by stream and in the reply to a command. */
let isNewer = (open_, revision: Wire.revision) =>
  switch open_.revision {
  | Some(last) => last.process != revision.process || revision.number >= last.number
  | None => true
  }

let stale = (client, open_, what: Wire.stale) =>
  switch (what, open_.phase) {
  /* Someone else is signed in now: nothing of this page may stay on show. Or a
     new screen was asked for, and only the new version can show it. */
  | (Viewer, _) | (Build, Fetching(_)) => client.browser.reload()
  | (Build, _) => Signal.set(client.link, Outdated)
  }

/* Opens the stream of a screen, if there is something to open it for. */
let rec listen = (client, open_) =>
  if (
    !isOver(open_) &&
    open_.close == None &&
    open_.questions != [] &&
    !client.browser.isHidden()
  ) {
    let questions = encodeURIComponent(Codec.print(Wire.questions, open_.questions))
    let url = `${Wire.live}?stamp=${encodeURIComponent(client.stamp)}&questions=${questions}`
    open_.close = Some(
      client.browser.listen(
        url,
        {
          answers: text =>
            switch Codec.parse(Wire.answered, text) {
            | Some(answered) => show(client, open_, answered)->ignore
            | None => Console.error("A message of the stream does not decode. It was: " ++ text)
            },
          stale: text => {
            stopStream(open_)
            Codec.parse(Wire.stale, text)->Option.forEach(what => stale(client, open_, what))
          },
          lost: (~isOver) => {
            if Signal.peek(client.link) == Settled {
              Signal.set(client.link, Offline)
            }
            /* Otherwise the browser tries again by itself. */
            if isOver {
              listenAgain(client, open_, ~seconds=2)
            }
          },
        },
      ),
    )
  }

and listenAgain = (client, open_, ~seconds) => {
  stopStream(open_)
  client.browser.after(~seconds, () => listen(client, open_))
}

and connected = client =>
  if Signal.peek(client.link) == Offline {
    Signal.set(client.link, Settled)
  }

/* `false`, and nothing written, if the answers cannot be shown. */
and show = (client, open_, {revision, answers}: Wire.answered) =>
  switch open_.phase {
  | Fetching(first) =>
    open_.revision = Some(revision)
    connected(client)
    first(answers)
    true
  | Showing({opened}) if isNewer(open_, revision) =>
    open_.revision = Some(revision)
    switch Screen.show(opened, answers) {
    | Ok() =>
      connected(client)
      client.browser.setTitle(Screen.title(opened))
      true
    /* A fault on the server. What is shown stays, and so does what was typed. */
    | Error(Failed(_)) =>
      Signal.set(client.link, Offline)
      listenAgain(client, open_, ~seconds=2)
      false
    | Error(denied) =>
      let denied = deny(client, open_, denied)
      /* Otherwise the next screen is on its way, and writing would cancel it. */
      if client.wanted === open_ {
        Async.mutate(client.shown, denied)
      }
      false
    }
  | Showing(_) | Over => false
  }

/* Nothing keeps such a screen up to date: it says so and links onwards. */
and deny = (client, open_, denied): App.shown => {
  leave(open_)
  if denied == Denied.NotSignedIn {
    client.app.signIn->Option.forEach(signIn =>
      client.browser.assign(signIn(Signal.peek(client.location)))
    )
  }
  {
    key: open_.key ++ "-denied",
    opened: client.app->App.denied(denied, connection(client, open_)),
  }
}

and connection = (client, open_): Connection.t => {
  status: client.status,
  send: async (~context, command) => {
    let {stamp} = client
    let request: Wire.request = {stamp, context, command, questions: open_.questions}
    let reply = switch await client.browser.post(
      Wire.command,
      Codec.print(Wire.request, request),
    ) {
    | text => Codec.parse(Wire.reply, text)
    | exception _ => None
    }
    let outcome: Connection.outcome = switch reply {
    | None => NotDone(Unreachable)
    | Some({result: Done}) => Done
    | Some({result: Refused(error)}) => Refused(error)
    | Some({result: Denied(denied)}) => NotDone(Denied(denied))
    | Some({result: Stale(what)}) =>
      stale(client, open_, what)
      NotDone(Outdated)
    }
    let answered = reply->Option.flatMap(({answered}) => answered)
    (outcome, () => answered->Option.mapOr(false, answered => show(client, open_, answered)))
  },
  isLeft: () => isOver(open_) || client.wanted !== open_,
}

let screenOf = (client, location) =>
  client.app->App.screen(location, ~fault=error => {
    Console.error2("The app's `screen` function threw.", error)
    "this browser"
  })

let openWith = (client, open_, screen: Screen.t, answers): App.shown =>
  switch screen.open_(answers, connection(client, open_)) {
  | Ok(opened) =>
    let shown = {App.key: open_.key, opened}
    open_.phase = Showing(shown)
    shown
  | Error(denied) => deny(client, open_, denied)
  }

let fetch = (client, location) => {
  let screen = screenOf(client, location)
  client.lastKey = client.lastKey + 1
  let open_ = newOpen(~key=client.lastKey, ~location, ~questions=screen.questions)
  client.wanted = open_
  Promise.make((resolve, _) => {
    let first = answers => {
      leave(client.showing)
      client.showing = open_
      resolve(openWith(client, open_, screen, answers))
    }
    if screen.questions == [] {
      first(Answers.fromArray([]))
    } else {
      open_.phase = Fetching(first)
      listen(client, open_)
    }
  })
}

/* The screen of a location. Never rejects: without a connection it stays
   pending, and the previous screen stays on show. */
let openLocation = (client, location): promise<App.shown> => {
  if client.wanted !== client.showing {
    leave(client.wanted)
  }
  if Signal.peek(client.link) == Outdated {
    client.browser.reload()
  }
  switch client.showing.phase {
  /* Back where they still are: what was typed there stays. */
  | Showing(shown) if client.showing.location == location =>
    client.wanted = client.showing
    Promise.resolve(shown)
  | _ => fetch(client, location)
  }
}

let make = (app, ~browser: Browser.t, ~location, {stamp, answered}: Wire.page) => {
  /* A new hash is a place on the same screen, and so is a link to where we are. */
  let place = Signal.make({...Signal.peek(location), Router.hash: ""}, ~equals=(a, b) => a == b)
  Effect.run(() => {
    Signal.set(place, {...Signal.get(location), hash: ""})
    None
  })

  /* The open screen is an async value over the location. The previous one stays
     while the next is fetched, and only the latest location settles. */
  let client = ref(None)
  let shown = Async.make(() => {
    let location = Signal.get(place)
    switch client.contents {
    | Some(client) => Signal.untrack(() => openLocation(client, location))
    /* The first run. `mutate` below gives the value. */
    | None => Promise.make((_, _) => ())
    }
  })

  let link = Signal.make(Connection.Settled)
  let status = Computed.make(() =>
    switch Signal.get(link) {
    | Settled if Async.isPending(() => Signal.get(shown)) => Connection.Loading
    | link => link
    }
  )

  /* The screen the server rendered, made again from the same answers and under
     the same key. */
  let here = Signal.peek(place)
  let screen = app->App.screen(here, ~fault=_ => "this page")
  let first = newOpen(~key=1, ~location=here, ~questions=screen.questions, ~revision=answered.revision)
  let made = {
    app,
    browser,
    stamp,
    link,
    location,
    shown,
    status,
    showing: first,
    wanted: first,
    lastKey: 1,
  }
  let opened = openWith(made, first, screen, answered.answers)
  Async.mutate(shown, isOver(first) ? {...opened, key: first.key} : opened)
  client := Some(made)

  listen(made, first)
  let both = act => [made.showing, made.wanted]->Array.forEach(act)
  /* A browser allows a server six connections over HTTP/1.1, for all its tabs
     together. A hidden tab gives its own back. */
  browser.onVisibilityChange(() => both(browser.isHidden() ? stopStream : open_ => listen(made, open_)))
  /* Signing out is a page load, and must not be overtaken by its own news. If
     the page stays after all, the streams come back. The wait is longer than a
     slow server takes, or they would come back to such news. */
  browser.onLeaving(() => both(open_ => listenAgain(made, open_, ~seconds=30)))
  made
}

let shown = client => client.shown
let status = client => client.status

let start = app => {
  Router.init()
  let page = switch Browser.textOf(Wire.pageId)->Option.flatMap(text => Codec.parse(Wire.page, text)) {
  | Some(page) => page
  | None =>
    JsError.throwWithMessage(
      `No page data in the element "${Wire.pageId}". Client.start takes over pages that KitServer.Server made.`,
    )
  }
  let client = make(app, ~browser=Browser.real, ~location=Router.location(), page)
  let focused = ref(Signal.peek(client.shown).key)
  let shown = Computed.make(() => [Signal.get(client.shown)])
  Hydration.hydrateById(() => App.root(shown), Wire.rootId)

  /* It follows the same signal as the root and was made later, so it runs when
     the new screen is in the document. */
  Effect.run(() => {
    Signal.get(shown)->Array.forEach(({key, opened}) => {
      client.browser.setTitle(Screen.title(opened))
      if key != focused.contents {
        focused := key
        Browser.focusFirstChild(Wire.rootId)
      }
    })
    None
  })
}
