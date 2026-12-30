type document = {title: string, content: string, data: string}

type config<'viewer> = {
  app: Kit.App.t,
  document: document => string,
  build: string,
  viewer: Web.Request.t => promise<'viewer>,
  viewerKey: 'viewer => string,
  queries: array<string>,
  answers: array<Answer.t<'viewer>>,
  handlers: array<Handler.t<'viewer>>,
  log: (~reference: string, string) => unit,
}

type t = {handle: Web.Request.t => promise<Web.Response.t>, changed: unit => unit}

/* A request the server cannot make sense of. */
exception Unreadable(string)
let maxQuestions = 20

@module("node:crypto") external randomUUID: unit => string = "randomUUID"
type hash
@module("node:crypto") external createHash: string => hash = "createHash"
@send external update: (hash, string) => hash = "update"
@send external digest: (hash, string) => string = "digest"

let hash = text => createHash("sha256")->update(text)->digest("hex")->String.slice(~start=0, ~end=16)

let describe: exn => string = %raw(`function (error) {
  const cause = error?._1 ?? error
  if (typeof cause === "string") return cause
  return cause?.stack ?? JSON.stringify(cause) ?? String(cause)
}`)

/* Finds wiring mistakes when the process starts, not when somebody visits. */
let byName = (items, ~name, ~kind) => {
  let found = Dict.make()
  items->Array.forEach(item => {
    if found->Dict.has(name(item)) {
      JsError.throwWithMessage(`Two ${kind} for "${name(item)}" were passed to Server.make. Remove one.`)
    }
    found->Dict.set(name(item), item)
  })
  found
}

let headers = contentType =>
  dict{
    "content-type": contentType,
    "cache-control": "no-store",
    "x-content-type-options": "nosniff",
    "referrer-policy": "same-origin",
    /* Xote sets `style="display: contents"` on the elements around its blocks,
       hence the exception for style attributes. */
    "content-security-policy": "default-src 'none'; script-src 'self'; style-src 'self'; style-src-attr 'unsafe-inline'; img-src 'self'; connect-src 'self'; form-action 'self'; base-uri 'none'; frame-ancestors 'none'",
  }

let statusOf = (denied: option<Kit.Denied.t>) =>
  switch denied {
  | None => 200
  | Some(NotSignedIn) => 401
  | Some(Forbidden) => 403
  | Some(NotFound) => 404
  | Some(Failed(_)) => 500
  }

let make = config => {
  let answers = config.answers->byName(~name=answer => answer.query, ~kind="answers")
  let handlers = config.handlers->byName(~name=handler => handler.context, ~kind="handlers")
  config.queries->Array.forEach(query =>
    if !(answers->Dict.has(query)) {
      JsError.throwWithMessage(
        `No answer for the query "${query}". Make one with Answer.make in its context's server package and pass it in Server.make's \`answers\`.`,
      )
    }
  )

  let live = Live.make()

  let fault = error => {
    let reference = randomUUID()->String.slice(~start=0, ~end=8)
    config.log(~reference, describe(error))
    reference
  }

  let answerOne = async (viewer, question: Kit.Answers.question) => {
    let answer = try {
      switch answers->Dict.get(question.query) {
      | None => throw(Unreadable(`There is no query "${question.query}".`))
      | Some({answer}) =>
        switch await answer(viewer, question.input) {
        | Some(answer) => answer
        | None =>
          throw(
            Unreadable(
              `The input of "${question.query}" does not decode. It was: ${JSON.stringify(
                  question.input,
                )}`,
            ),
          )
        }
      }
    } catch {
    | error => Error(Kit.Denied.Failed(fault(error)))
    }
    (question, answer)
  }

  /* The revision is read first: the answers may be newer than it, never older. */
  let answerAll = async (viewer, questions): Kit.Wire.answered => {
    let revision = Live.revision(live)
    let answered = await Promise.all(questions->Array.map(question => answerOne(viewer, question)))
    {revision, answers: Kit.Answers.fromArray(answered)}
  }

  let viewerHash = viewer => hash(config.viewerKey(viewer))
  let stampOf = viewer => `${config.build}.${viewerHash(viewer)}`
  let staleness = (stamp, viewer): option<Kit.Wire.stale> =>
    if stamp == stampOf(viewer) {
      None
    } else if stamp->String.endsWith("." ++ viewerHash(viewer)) {
      Some(Build)
    } else {
      Some(Viewer)
    }

  /* No `await` from here to the end of the render: `Router` keeps one location
     for the whole process, and links read its base path. */
  let render = (location: Router.location, opened, ~status, ~page: Kit.Wire.page) => {
    Router.initSSR(~pathname=location.pathname, ~search=location.search, ())
    let content = SSR.renderToString(() => Kit.App.root(Signal.make([{Kit.App.key: "1", opened}])))
    let data =
      Kit.Codec.print(Kit.Wire.page, page)->String.replaceAll("<", "\\u003c")
    Web.Response.make(
      config.document({
        title: Kit.Screen.title(opened),
        content,
        data: `<script type="application/json" id="${Kit.Wire.pageId}">${data}</script>`,
      }),
      {status, headers: headers("text/html; charset=utf-8")},
    )
  }

  let showPage = async request => {
    let {pathname, search} = Web.url(request)
    let location: Router.location = {pathname, search, hash: ""}
    let viewer = await config.viewer(request)
    let connection = Kit.Connection.onServer()
    let nothing: Kit.Wire.answered = {
      revision: Live.revision(live),
      answers: Kit.Answers.empty,
    }
    let show = (opened, denied, shown) =>
      render(location, opened, ~status=statusOf(denied), ~page={stamp: stampOf(viewer), shown})
    switch config.app->Kit.App.screen(location) {
    | Error(error) =>
      let denied = Kit.Denied.Failed(fault(error))
      show(config.app->Kit.App.denied(denied, connection), Some(denied), nothing)
    | Ok(screen) =>
      let shown = await answerAll(viewer, screen.questions)
      switch screen.open_(shown.answers, connection) {
      | Ok(opened) => show(opened, None, shown)
      | Error(NotSignedIn) => Web.redirect(config.app.signIn(location))
      | Error(denied) =>
        show(config.app->Kit.App.denied(denied, connection), Some(denied), shown)
      }
    }
  }

  let streamAnswers = request => {
    let url = Web.url(request)
    let questions =
      url->Web.Url.param("questions")->Option.flatMap(text => Kit.Codec.parse(Kit.Wire.questions, text))
    switch (url->Web.Url.param("stamp"), questions) {
    | (Some(stamp), Some(questions)) if Array.length(questions) <= maxQuestions =>
      /* Who is asking is looked up again for each message: they may have signed
         out since the last one. */
      let message = async () => {
        let viewer = await config.viewer(request)
        switch staleness(stamp, viewer) {
        | Some(stale) => ("stale", Kit.Codec.print(Kit.Wire.stale, stale), true)
        | None =>
          let answered = await answerAll(viewer, questions)
          ("answers", Kit.Codec.print(Kit.Wire.answered, answered), false)
        }
      }
      Web.Response.stream(
        Live.stream(live, ~message),
        {status: 200, headers: headers("text/event-stream")},
      )
    | _ =>
      Web.text(~status=400, `Expected a stamp and at most ${Int.toString(maxQuestions)} questions.`)
    }
  }

  let reply = (~status, ~shown=?, result) =>
    Web.Response.make(
      Kit.Codec.print(Kit.Wire.reply, {result, shown}),
      {status, headers: headers("application/json")},
    )

  let runCommand = async (request: Web.Request.t) =>
    if !Web.isSameOrigin(request) {
      Web.text(~status=403, "Commands are accepted from this site's own pages only.")
    } else {
      switch Kit.Codec.parse(Kit.Wire.request, await Web.Request.text(request)) {
      | Some({stamp, context, command, questions}) if Array.length(questions) <= maxQuestions =>
        let viewer = await config.viewer(request)
        switch (staleness(stamp, viewer), handlers->Dict.get(context)) {
        | (Some(stale), _) => reply(~status=409, Stale(stale))
        | (None, None) =>
          let known = handlers->Dict.keysToArray->Array.join(", ")
          reply(
            ~status=400,
            Crashed(
              fault(
                Unreadable(
                  `No handler for the commands of "${context}". Server.make was given handlers for: ${known}.`,
                ),
              ),
            ),
          )
        | (None, Some({handle})) =>
          switch await handle(viewer, command) {
          | None =>
            let problem = `A command of "${context}" does not decode. It was: ${JSON.stringify(command)}`
            reply(~status=400, Crashed(fault(Unreadable(problem))))
          | Some(Error(denied)) => reply(~status=403, Denied(denied))
          | Some(Ok(decided)) =>
            if decided->Result.isOk {
              Live.raise(live)
            }
            let shown = await answerAll(viewer, questions)
            switch decided {
            | Ok() => reply(~status=200, ~shown, Done)
            | Error(error) => reply(~status=422, ~shown, Refused(error))
            }
          | exception error => reply(~status=500, Crashed(fault(error)))
          }
        }
      | _ => Web.text(~status=400, "This is not a command the server can read.")
      }
    }

  let handle = async (request: Web.Request.t) =>
    try {
      switch (request.method, Web.url(request).pathname) {
      | ("GET", path) if path == Kit.Wire.live => streamAnswers(request)
      | ("POST", path) if path == Kit.Wire.command => await runCommand(request)
      | ("GET", _) => await showPage(request)
      | _ => Web.text(~status=405, "Method not allowed.")
      }
    } catch {
    | error => Web.text(~status=500, `Something went wrong. Reference: ${fault(error)}`)
    }

  {handle, changed: () => Live.raise(live)}
}
