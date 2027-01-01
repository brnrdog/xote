type answer<'actor> = {
  query: string,
  /* `None` when the input does not decode. */
  answer: (option<'actor>, JSON.t) => promise<option<result<JSON.t, Live.Denied.t>>>,
}

let publicAnswer = (query: Live.Query.t<'input, 'output>, fn) => {
  query: query.name,
  answer: async (actor, json) =>
    switch query.input.decode(json) {
    | None => None
    | Some(input) => Some((await fn(actor, input))->Result.map(query.output.encode))
    },
}

let answer = (query, fn) =>
  publicAnswer(query, async (actor, input) =>
    switch actor {
    | Some(actor) => await fn(actor, input)
    | None => Error(Live.Denied.NotSignedIn)
    }
  )

type commands<'actor> = {
  context: string,
  /* `None` when the command does not decode. */
  carryOut: ('actor, JSON.t) => promise<option<result<unit, JSON.t>>>,
}

let commands = (commands: Live.Commands.t<'command, 'error>, fn) => {
  context: commands.context,
  carryOut: async (actor, json) =>
    switch commands.command.decode(json) {
    | None => None
    | Some(command) =>
      let decided = await fn(actor, command)
      Some(decided->Result.mapError(commands.error.encode))
    },
}

type route = {
  path: string,
  post: Web.Request.t => promise<result<Web.Response.t, Web.Response.t>>,
}

/* A request the server cannot make sense of. */
exception Unreadable(string)

let publicPost = (path, fn) => {
  path,
  post: async request => {
    let contentType = request->Web.contentType
    if contentType->String.startsWith("multipart/") {
      throw(
        Unreadable(
          `The form for ${path} was sent as "multipart/form-data". Leave out its enctype.`,
        ),
      )
    }
    let field = await Web.formFields(request)
    await fn(request, field)
  },
}

type context<'actor> = {
  answers: array<answer<'actor>>,
  commands: array<commands<'actor>>,
  routes: array<route>,
}

let context = (~answers=[], ~commands=?, ~routes=[]) => {
  answers,
  commands: commands->Option.mapOr([], commands => [commands]),
  routes,
}

let actingAs = (context, actorOf) => {
  answers: context.answers->Array.map(({query, answer}) => {
    query,
    answer: (user, input) => answer(user->Option.map(actorOf), input),
  }),
  commands: context.commands->Array.map(({context, carryOut}) => {
    context,
    carryOut: (user, command) => carryOut(actorOf(user), command),
  }),
  routes: context.routes,
}

type config<'user> = {
  app: Live.App.t,
  assets: string,
  session: Session.t<'user>,
  contexts: array<context<'user>>,
  lang?: string,
  head?: string,
  log?: (~reference: string, string) => unit,
}

let maxQuestions = 20

@module("node:crypto") external randomUUID: unit => string = "randomUUID"
/* On one line and not too long, or a visitor could write lines of the log. */
let quoted = json => JSON.stringify(json)->String.slice(~start=0, ~end=300)

let describe: exn => string = %raw(`function (error) {
  const cause = error?._1 ?? error
  if (typeof cause === "string") return cause
  return cause?.stack ?? JSON.stringify(cause) ?? String(cause)
}`)

/* Finds mistakes in the contexts when the process starts, not when somebody visits. */
let byName = (items, ~name, ~kind) => {
  let found = Map.make()
  items->Array.forEach(item => {
    if found->Map.has(name(item)) {
      JsError.throwWithMessage(
        `Two ${kind} for "${name(item)}" are in the contexts of this server. Remove one.`,
      )
    }
    found->Map.set(name(item), item)
  })
  found
}

let checkPath = path =>
  if !(path->String.startsWith("/")) {
    JsError.throwWithMessage(`The path of a form starts with "/". This one does not: "${path}".`)
  } else if path == Live.Wire.command {
    JsError.throwWithMessage(`Xote Live itself uses ${path}. Give the form another path.`)
  }

let headers = contentType =>
  dict{
    "content-type": contentType,
    "cache-control": "no-store",
    "x-content-type-options": "nosniff",
    "referrer-policy": "same-origin",
    /* Xote sets `style="display: contents"` on the elements around its blocks,
     hence the exception for style attributes. */
    "content-security-policy": "default-src 'none'; script-src 'self'; style-src 'self'; style-src-attr 'unsafe-inline'; img-src 'self'; font-src 'self'; connect-src 'self'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'",
  }

let statusOf = (denied: Live.Denied.t) =>
  switch denied {
  | NotSignedIn => 401
  | NotFound => 404
  | Failed(_) => 500
  }

let statusOfFault = error =>
  switch error {
  | Unreadable(_) => 400
  | _ => 500
  }

let toStderr = (~reference, details) => Console.error(`[${reference}] ${details}`)

let make = ({app, session, contexts} as config) => {
  let answers =
    contexts
    ->Array.flatMap(({answers}) => answers)
    ->byName(~name=({query}) => query, ~kind="answers")
  let commands =
    contexts
    ->Array.flatMap(({commands}) => commands)
    ->byName(~name=({context}) => context, ~kind="sets of commands")
  let routes =
    contexts->Array.flatMap(({routes}) => routes)->byName(~name=({path}) => path, ~kind="routes")
  routes->Map.forEachWithKey((_, path) => checkPath(path))
  let assets = Assets.load(config.assets)
  let document = Document.make(
    ~assets,
    ~lang=config.lang->Option.getOr("en"),
    ~head=config.head->Option.getOr(""),
  )
  let log = config.log->Option.getOr(toStderr)
  let live = Streams.make()

  let fault = error => {
    let reference = randomUUID()->String.slice(~start=0, ~end=8)
    log(~reference, describe(error))
    reference
  }

  let answerOne = async (user, question: Live.Answers.question) => {
    let answer = try {
      switch answers->Map.get(question.query) {
      | None =>
        let query = quoted(String(question.query))
        throw(
          Unreadable(
            `No answer for the query ${query}. Add a Server.answer for it to the \`answers\` of its Server.context, and that context to the \`contexts\` of the server.`,
          ),
        )
      | Some({answer}) =>
        switch await answer(user, question.input) {
        /* Its text is for the log. */
        | Some(Error(Failed(details))) => Error(Live.Denied.Failed(fault(Failure(details))))
        | Some(answer) => answer
        | None =>
          throw(
            Unreadable(
              `The input of "${question.query}" does not decode. It was: ${quoted(question.input)}`,
            ),
          )
        }
      }
    } catch {
    | error => Error(Live.Denied.Failed(fault(error)))
    }
    (question, answer)
  }

  /* The revision is read first: the answers may be newer than it, never older. */
  let answerAll = async (viewer: option<Session.viewer<_>>, questions): Live.Wire.answered => {
    let revision = Streams.revision(live)
    let user = viewer->Option.map(({user}) => user)
    let answered = await Promise.all(questions->Array.map(question => answerOne(user, question)))
    {revision, answers: Live.Answers.fromArray(answered)}
  }

  let viewerHash = (viewer: option<Session.viewer<_>>) =>
    Hash.sha256(viewer->Option.mapOr("", ({key}) => "signed in: " ++ key))
  let stampOf = viewer => `${assets.build}.${viewerHash(viewer)}`
  let staleness = (stamp, viewer): option<Live.Wire.stale> =>
    if stamp == stampOf(viewer) {
      None
    } else if stamp->String.endsWith("." ++ viewerHash(viewer)) {
      Some(Build)
    } else {
      Some(Viewer)
    }

  /* No `await` from here to the end of the render: `Router` keeps one location
   for the whole process, and links read its base path. */
  let render = (location: Router.location, opened, ~status, ~page: Live.Wire.page) => {
    Router.initSSR(~pathname=location.pathname, ~search=location.search, ())
    let content = SSR.renderToString(() =>
      Live.App.root(Signal.make([{Live.App.key: "1", opened}]))
    )
    let data = Live.Codec.print(Live.Wire.page, page)->String.replaceAll("<", "\\u003c")
    Web.Response.make(
      document(
        ~title=Live.Screen.title(opened),
        ~content,
        ~data=`<script type="application/json" id="${Live.Wire.pageId}">${data}</script>`,
      ),
      {status, headers: headers("text/html; charset=utf-8")},
    )
  }

  let showPage = async request => {
    let {pathname, search} = Web.url(request)
    let location: Router.location = {pathname, search, hash: ""}
    let viewer = await session(request)
    let screen = app->Live.App.screen(location, ~fault)
    let answered = await answerAll(viewer, screen.questions)
    let page: Live.Wire.page = {stamp: stampOf(viewer), answered}
    let connection = Live.Connection.onServer()
    switch screen.open_(answered.answers, connection) {
    | Ok(opened) => render(location, opened, ~status=200, ~page)
    | Error(denied) =>
      switch (denied, app->Live.App.signInFrom(location)) {
      | (NotSignedIn, Some(address)) => Web.redirect(address)
      | _ =>
        if denied == NotSignedIn && app.signIn != None {
          fault(
            Failure(
              `The screen at ${location.pathname} is where visitors sign in, and it needs somebody who is signed in. Take what asks for that out of its needs, or answer it with Server.publicAnswer.`,
            ),
          )->ignore
        }
        let opened = app->Live.App.denied(denied, connection)
        render(location, opened, ~status=statusOf(denied), ~page)
      }
    }
  }

  let streamAnswers = request => {
    let url = Web.url(request)
    let questions =
      url
      ->Web.Url.param("questions")
      ->Option.flatMap(text => Live.Codec.parse(Live.Wire.questions, text))
    switch (url->Web.Url.param("stamp"), questions) {
    | (Some(stamp), Some(questions)) if Array.length(questions) <= maxQuestions =>
      /* Who is asking is looked up again for each message: they may have signed
       out since the last one. */
      let message = async () => {
        let answers = answered => ("answers", Live.Codec.print(Live.Wire.answered, answered), false)
        switch await session(request) {
        | viewer =>
          switch staleness(stamp, viewer) {
          | Some(stale) => ("stale", Live.Codec.print(Live.Wire.stale, stale), true)
          | None => answers(await answerAll(viewer, questions))
          }
        | exception error =>
          let failed = Error(Live.Denied.Failed(fault(error)))
          answers({
            revision: Streams.revision(live),
            answers: Live.Answers.fromArray(questions->Array.map(question => (question, failed))),
          })
        }
      }
      Web.Response.stream(
        Streams.stream(live, ~message),
        {status: 200, headers: headers("text/event-stream")},
      )
    | _ =>
      throw(
        Unreadable(
          `A stream needs a stamp and at most ${Int.toString(
              maxQuestions,
            )} questions. The address was: ${quoted(String(request.url))}`,
        ),
      )
    }
  }

  let reply = (~status, ~answered=?, result) =>
    Web.Response.make(
      Live.Codec.print(Live.Wire.reply, {result, answered}),
      {status, headers: headers("application/json")},
    )

  let runCommand = async (request: Web.Request.t) => {
    if !Web.isSameOrigin(request) {
      throw(
        Unreadable(`A command was not from a page of this site. ${Web.originMismatch(request)}`),
      )
    }
    let {stamp, context, command, questions} = switch Live.Codec.parse(
      Live.Wire.request,
      await Web.Request.text(request),
    ) {
    | Some(request) if Array.length(request.questions) <= maxQuestions => request
    | _ =>
      throw(
        Unreadable(
          `A command's request does not decode, or has over ${Int.toString(
              maxQuestions,
            )} questions.`,
        ),
      )
    }
    let viewer = await session(request)
    switch (staleness(stamp, viewer), commands->Map.get(context), viewer) {
    | (Some(stale), _, _) => reply(~status=409, Stale(stale))
    | (None, None, _) =>
      let known = commands->Map.keys->Array.fromIterator->Array.join(", ")
      throw(
        Unreadable(
          `Nothing carries out the commands of ${quoted(
              String(context),
            )}. The contexts of this server have Server.commands for: ${known}.`,
        ),
      )
    | (None, Some(_), None) => reply(~status=statusOf(NotSignedIn), Denied(NotSignedIn))
    | (None, Some({carryOut}), Some({user})) =>
      let decided = switch await carryOut(user, command) {
      | Some(decided) => decided
      | None =>
        throw(Unreadable(`A command of "${context}" does not decode. It was: ${quoted(command)}`))
      }
      if decided->Result.isOk {
        Streams.raise(live)
      }
      let answered = await answerAll(viewer, questions)
      switch decided {
      | Ok() => reply(~status=200, ~answered, Done)
      | Error(error) => reply(~status=422, ~answered, Refused(error))
      }
    }
  }

  let runRoute = async (route, request) =>
    if !Web.isSameOrigin(request) {
      let reference = fault(
        Unreadable(`A form was not from a page of this site. ${Web.originMismatch(request)}`),
      )
      Web.text(
        ~status=403,
        `This form was not sent from a page of this site. Reference: ${reference}`,
      )
    } else {
      switch await route.post(request) {
      | Ok(response) =>
        Streams.raise(live)
        response
      | Error(response) => response
      }
    }

  let isReadable = path =>
    switch decodeURIComponent(path) {
    | _ => true
    | exception _ => false
    }

  async (request: Web.Request.t) =>
    try {
      let {pathname} = Web.url(request)
      switch (request.method, routes->Map.get(pathname)) {
      | ("POST", Some(route)) => await runRoute(route, request)
      | ("GET" | "HEAD", _) if pathname->String.startsWith(Assets.path) => assets.serve(request)
      | _ if !isReadable(pathname) => Web.text(~status=400, "This address cannot be read.")
      | ("GET", _) if pathname == Live.Wire.live => streamAnswers(request)
      | ("POST", _) if pathname == Live.Wire.command =>
        /* A fault is a reply too, or the browser could not tell it from silence. */
        try await runCommand(request) catch {
        | error => reply(~status=statusOfFault(error), Denied(Failed(fault(error))))
        }
      | ("GET" | "HEAD", _) => await showPage(request)
      | _ => Web.text(~status=405, "Method not allowed.")
      }
    } catch {
    | error =>
      Web.text(~status=statusOfFault(error), `Something went wrong. Reference: ${fault(error)}`)
    }
}

@val @scope("process") external env: dict<string> = "env"

let start = config => {
  /* One that is empty counts as not there. For Node an empty host is every
   network the machine is on. */
  let setting = name => env->Dict.get(name)->Option.filter(text => text != "")
  let host = setting("HOST")->Option.getOr("127.0.0.1")
  let port = switch setting("PORT") {
  | None => 3000
  | Some(text) =>
    switch Int.fromString(text) {
    | Some(port) if Int.toString(port) == text => port
    | _ => JsError.throwWithMessage(`PORT has to be a number. It is "${text}".`)
    }
  }
  make(config)->NodeHttp.serve(~port, ~host, ~onListening=port =>
    Console.log(`Listening on http://${host}:${Int.toString(port)}`)
  )
}
