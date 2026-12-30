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

let answered = (page, data) => {
  page.internal.answered = data
  prepare(page)
}

let assume = (page, assume) => {
  let assumption = {assume: assume}
  page.internal.assumptions = [...page.internal.assumptions, assumption]
  commit([prepare(page)])
  () =>
    page.internal.assumptions = page.internal.assumptions->Array.filter(other =>
      other !== assumption
    )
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

let action = (page, commands: Commands.t<'command, 'error>): Action.t<'data, 'command, 'error> => {
  let {connection} = page.internal
  let state = Signal.make(Action.Idle)

  let outcome = (outcome: Connection.outcome): Action.state<'error> =>
    switch outcome {
    | Done => Done
    | NotDone(problem) => NotDone(problem)
    | Refused(json) =>
      switch commands.error.decode(json) {
      | Some(error) => Refused(error)
      | None =>
        Console.error(
          `An error of "${commands.context}" does not decode. Compare encode and decode in its error codec. It was: ${JSON.stringify(
              json,
            )}`,
        )
        NotDone(Denied(Failed("this browser")))
      }
    }

  let send = async (json, assumed, onDone) => {
    let forget = switch assumed {
    | Some(fn) => assume(page, fn)
    | None => () => ()
    }
    /* In the browser this is `Client.connection`. */
    let (sent, show) = await connection.send(~context=commands.context, json)
    let next = outcome(sent)
    Signal.batch(() => {
      forget()
      /* The assumption goes in any case, also when no answers can replace it. */
      if !show() {
        commit([prepare(page)])
      }
      Signal.set(state, next)
    })
    if next == Done && !connection.isLeft() {
      onDone()
    }
  }

  {
    state,
    run: (command, ~assume=?, ~onDone=() => ()) =>
      if Signal.peek(state) != Sending {
        /* First, so that a codec that throws leaves the button as it was. */
        let json = commands.command.encode(command)
        Signal.set(state, Sending)
        send(json, assume, onDone)->ignore
      },
  }
}
