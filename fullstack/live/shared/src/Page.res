type assumption<'data> = {assume: 'data => 'data}

type internal<'data> = {
  mutable answered: 'data,
  mutable assumptions: array<assumption<'data>>,
  mutable selects: array<'data => unit>,
  connection: Connection.t,
}

type t<'data> = {
  data: Signal.t<'data>,
  status: Signal.t<Connection.status>,
  internal: internal<'data>,
}

let make = (answered, connection: Connection.t) => {
  data: Signal.make(answered),
  status: connection.status,
  internal: {answered, assumptions: [], selects: [], connection},
}

/* The two halves of a write. Selects go first, so that a condition closes before
 the text inside it sees data it cannot handle. */
type write = {writeSelects: unit => unit, writeData: unit => unit}

let prepare = page => {
  let next = Reuse.equalParts(
    Signal.peek(page.data),
    page.internal.assumptions->Array.reduce(page.internal.answered, (data, {assume}) =>
      switch assume(data) {
      | assumed => assumed
      | exception error =>
        Console.error2("An `assume` function threw. The page shows what the server said.", error)
        data
      }
    ),
  )
  {
    writeSelects: () => page.internal.selects->Array.forEach(write => write(next)),
    writeData: () => Signal.set(page.data, next),
  }
}

let commit = (writes: array<write>) =>
  Signal.batch(() => {
    writes->Array.forEach(write => write.writeSelects())
    writes->Array.forEach(write => write.writeData())
  })

/* A view or a decoder that throws is a bug of the app. It must not keep an
 action from settling. */
let logged = (act, ~orElse) =>
  switch act() {
  | result => result
  | exception error =>
    Console.error2("Showing the page's data threw.", error)
    orElse
  }

let answered = (page, data) => {
  page.internal.answered = data
  prepare(page)
}

let assume = (page, assume) => {
  let assumption = {assume: assume}
  page.internal.assumptions = [...page.internal.assumptions, assumption]
  logged(() => commit([prepare(page)]), ~orElse=())
  () =>
    page.internal.assumptions =
      page.internal.assumptions->Array.filter(other => other !== assumption)
}

let select = (page, fn) => {
  let signal = Signal.make(fn(Signal.peek(page.data)), ~equals=(a, b) => a == b)
  let write = data =>
    switch fn(data) {
    | value => Signal.set(signal, value)
    /* The block this belongs to may be about to close, with data it was not
     written for. */
    | exception _ => ()
    }
  page.internal.selects = [...page.internal.selects, write]
  View.onCleanup(() =>
    page.internal.selects = page.internal.selects->Array.filter(other => other !== write)
  )
  signal
}

type sent = {json: JSON.t, forget: unit => unit, onDone: unit => unit}

let action = (page, commands: Commands.t<'command, 'error>): Action.t<'data, 'command, 'error> => {
  let {connection} = page.internal
  let state = Signal.make(Action.Idle)

  let outcome = (outcome: Connection.outcome): Action.state<'error> =>
    switch outcome {
    | Done => Done
    | NotDone(problem) => NotDone(problem)
    | Refused(json) =>
      switch try commands.error.decode(json) catch {
      | _ => None
      } {
      | Some(error) => Refused(error)
      | None =>
        Console.error(
          `An error of "${commands.context}" does not decode with its error codec. Look for a codec from Codec.make whose halves differ. It was: ${JSON.stringify(
              json,
            )}`,
        )
        NotDone(Denied(Failed("this browser")))
      }
    }

  /* The first is on its way, and the others wait for it. */
  let queue: array<sent> = []
  /* How it went, since the queue was last empty. */
  let worst = ref(Action.Done)

  let rec sendFirst = async ({json, forget, onDone}) => {
    /* In the browser this is `Client.connection`. */
    let (sent, show) = await connection.send(~context=commands.context, json)
    let result = outcome(sent)
    if result != Done {
      worst := result
    }
    let settled = switch result {
    | NotDone(_) => queue->Array.length
    | _ => 1
    }
    let forgets = [
      forget,
      ...queue->Array.slice(~start=1, ~end=settled)->Array.map(sent => sent.forget),
    ]
    queue->Array.splice(~start=0, ~remove=settled, ~insert=[])
    let next = queue[0]
    let settle = () => {
      forgets->Array.forEach(forget => forget())

      /* The assumption goes in any case, also when no answers can replace it. */
      if !logged(show, ~orElse=false) {
        commit([prepare(page)])
      }
      if next->Option.isNone {
        Signal.set(state, worst.contents)
      }
    }
    logged(() => Signal.batch(settle), ~orElse=())
    next->Option.forEach(next => sendFirst(next)->ignore)
    if result == Done && !connection.isLeft() {
      onDone()
    }
  }

  {
    state,
    run: (command, ~assume as assumed=?, ~onDone=() => ()) => {
      /* First, so that a codec that throws leaves everything as it was. */
      let json = commands.command.encode(command)
      let last = queue->Array.at(-1)
      if last->Option.mapOr(true, last => last.json != json) {
        if last->Option.isNone {
          worst := Done
        }
        Signal.set(state, Sending)
        let forget = assumed->Option.mapOr(() => (), fn => assume(page, fn))
        let sent = {json, forget, onDone}
        queue->Array.push(sent)
        if last->Option.isNone {
          sendFirst(sent)->ignore
        }
      }
    },
  }
}
