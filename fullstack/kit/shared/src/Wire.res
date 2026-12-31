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
/** The element around what is rendered. */
let rootId = "root"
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

let stale = Codec.named(stale =>
  switch stale {
  | Build => "build"
  | Viewer => "viewer"
  }
, [Build, Viewer])

type page = {stamp: string, answered: answered}

let page: Codec.t<page> = Codec.make(
  ~encode=page => JSON.Object(
    dict{"stamp": JSON.String(page.stamp), "answered": answered.encode(page.answered)},
  ),
  ~decode=json =>
    switch json {
    | JSON.Object(dict{"stamp": JSON.String(stamp), "answered": json}) =>
      answered.decode(json)->Option.map((answered): page => {stamp, answered})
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

let result: Codec.t<result> = Codec.make(
  ~encode=result =>
    switch result {
    | Done => JSON.String("done")
    | Refused(error) => JSON.Object(dict{"refused": error})
    | Denied(denied) => JSON.Object(dict{"denied": Denied.codec.encode(denied)})
    | Stale(what) => JSON.Object(dict{"stale": stale.encode(what)})
    },
  ~decode=json =>
    switch json {
    | JSON.String("done") => Some(Done)
    | JSON.Object(dict{"refused": error}) => Some(Refused(error))
    | JSON.Object(dict{"denied": denied}) =>
      Denied.codec.decode(denied)->Option.map(denied => Denied(denied))
    | JSON.Object(dict{"stale": what}) => stale.decode(what)->Option.map(what => Stale(what))
    | _ => None
    },
)

type reply = {result: result, answered: option<answered>}

let reply: Codec.t<reply> = {
  let answered = Codec.option(answered)
  Codec.make(
    ~encode=reply => JSON.Object(
      dict{"result": result.encode(reply.result), "answered": answered.encode(reply.answered)},
    ),
    ~decode=json =>
      switch json {
      | JSON.Object(dict{"result": resultJson, "answered": answeredJson}) =>
        switch (result.decode(resultJson), answered.decode(answeredJson)) {
        | (Some(result), Some(answered)) => Some({result, answered})
        | _ => None
        }
      | _ => None
      },
  )
}
