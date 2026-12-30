/***
What the kit's three URLs say to each other. An app does not use this.

- Any page: HTML, with a `page` as JSON in the element `pageId`.
- `GET live?stamp=…&questions=…`: server-sent events. `answers` carries an
  `answered`, first at once and then after each change. `stale` says that the
  page is out of date, and ends the stream.
- `POST command` with a `request`: a `reply`.
*/

/** Orders sets of answers. Numbers compare within one server process. */
type revision = {process: string, number: int}
type answered = {revision: revision, answers: Answers.t}

/** What changed since the page was made: the app, or who is asking. */
type stale = Build | Viewer

let pageId = "page-data"
let live = "/_live"
let command = "/_command"

let revision: Codec.t<revision> = Codec.make(
  ~encode=({process, number}) => JSON.Object(
    dict{"process": JSON.String(process), "number": Codec.int.encode(number)},
  ),
  ~decode=json =>
    switch json {
    | JSON.Object(dict{"process": JSON.String(process), "number": JSON.Number(number)}) =>
      Some({process, number: Float.toInt(number)})
    | _ => None
    },
)

let answered: Codec.t<answered> = Codec.make(
  ~encode=set => JSON.Object(
    dict{
      "revision": revision.encode(set.revision),
      "answers": Answers.codec.encode(set.answers),
    },
  ),
  ~decode=json =>
    switch json {
    | JSON.Object(dict{"revision": revisionJson, "answers": answersJson}) =>
      switch (revision.decode(revisionJson), Answers.codec.decode(answersJson)) {
      | (Some(revision), Some(answers)) => Some({revision, answers})
      | _ => None
      }
    | _ => None
    },
)

let stale: Codec.t<stale> = Codec.make(
  ~encode=stale =>
    JSON.String(
      switch stale {
      | Build => "build"
      | Viewer => "viewer"
      },
    ),
  ~decode=json =>
    switch json {
    | JSON.String("build") => Some(Build)
    | JSON.String("viewer") => Some(Viewer)
    | _ => None
    },
)

type page = {stamp: string, shown: answered}

let page: Codec.t<page> = Codec.make(
  ~encode=({stamp, shown}) => JSON.Object(
    dict{"stamp": JSON.String(stamp), "shown": answered.encode(shown)},
  ),
  ~decode=json =>
    switch json {
    | JSON.Object(dict{"stamp": JSON.String(stamp), "shown": shown}) =>
      answered.decode(shown)->Option.map(shown => {stamp, shown})
    | _ => None
    },
)

let questions = Codec.array(Answers.question)

type request = {
  stamp: string,
  context: string,
  command: JSON.t,
  /** The sender's screen, so that the reply can answer it again. */
  questions: array<Answers.question>,
}

let request: Codec.t<request> = Codec.make(
  ~encode=request => JSON.Object(
    dict{
      "stamp": JSON.String(request.stamp),
      "context": JSON.String(request.context),
      "command": request.command,
      "questions": questions.encode(request.questions),
    },
  ),
  ~decode=json =>
    switch json {
    | JSON.Object(dict{
        "stamp": JSON.String(stamp),
        "context": JSON.String(context),
        "command": command,
        "questions": questionsJson,
      }) =>
      questions.decode(questionsJson)->Option.map(questions => {stamp, context, command, questions})
    | _ => None
    },
)

type result =
  | Done
  | Refused(JSON.t)
  | Denied(Denied.t)
  | Stale(stale)
  | Crashed(string)

let result: Codec.t<result> = Codec.make(
  ~encode=result =>
    switch result {
    | Done => JSON.String("done")
    | Refused(error) => JSON.Object(dict{"refused": error})
    | Denied(denied) => JSON.Object(dict{"denied": Denied.codec.encode(denied)})
    | Stale(what) => JSON.Object(dict{"stale": stale.encode(what)})
    | Crashed(reference) => JSON.Object(dict{"crashed": JSON.String(reference)})
    },
  ~decode=json =>
    switch json {
    | JSON.String("done") => Some(Done)
    | JSON.Object(dict{"refused": error}) => Some(Refused(error))
    | JSON.Object(dict{"denied": denied}) =>
      Denied.codec.decode(denied)->Option.map(denied => Denied(denied))
    | JSON.Object(dict{"stale": what}) => stale.decode(what)->Option.map(what => Stale(what))
    | JSON.Object(dict{"crashed": JSON.String(reference)}) => Some(Crashed(reference))
    | _ => None
    },
)

type reply = {result: result, shown: option<answered>}

let reply: Codec.t<reply> = {
  let shown = Codec.option(answered)
  Codec.make(
    ~encode=reply => JSON.Object(
      dict{"result": result.encode(reply.result), "shown": shown.encode(reply.shown)},
    ),
    ~decode=json =>
      switch json {
      | JSON.Object(dict{"result": resultJson, "shown": shownJson}) =>
        switch (result.decode(resultJson), shown.decode(shownJson)) {
        | (Some(result), Some(shown)) => Some({result, shown})
        | _ => None
        }
      | _ => None
      },
  )
}
