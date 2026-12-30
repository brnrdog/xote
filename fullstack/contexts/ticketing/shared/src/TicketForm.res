/* What this context's forms have in common. */

@get external value: Dom.element => string = "value"
@set external setValue: (Dom.element, string) => unit = "value"
@send external preventDefault: Dom.event => unit = "preventDefault"
type target
@get external target: Dom.event => target = "target"
@get external targetValue: target => string = "value"

/* A field, its label and what is wrong with it. `text` and the field follow each
   other. That starts when the page is live and with what is in the field by then:
   a bound `value` would wipe what somebody typed before. */
module Field = {
  @xote.component
  let make = (
    ~name: string,
    ~label: string,
    ~text: Signal.t<string>,
    ~field: Ticket.field,
    ~problems: Signal.t<array<(Ticket.field, string)>>,
    ~state: Signal.t<Kit.Action.state<Ticket.error>>,
    ~rows: int,
  ) => {
    let element = View.Ref.make()
    View.onMount(() =>
      View.Ref.peek(element)->Option.forEach(element => {
        if value(element) != "" {
          Signal.set(text, value(element))
        }
        Effect.run(() => {
          let text = Signal.get(text)
          if value(element) != text {
            setValue(element, text)
          }
          None
        })
      })
    )
    let problem = Computed.make(() =>
      Signal.get(problems)->Array.find(((of_, _)) => of_ == field)->Option.mapOr("", ((_, words)) => words)
    )
    let problemId = `${name}-problem`
    let readOnly = () => Signal.get(state) == Sending
    let onInput = event => Signal.set(text, event->target->targetValue)
    let attrs = [
      ("aria-describedby", MaybeSignal.static(problemId)),
      (
        "aria-invalid",
        MaybeSignal.reactive(Computed.make(() => Signal.get(problem) == "" ? "false" : "true")),
      ),
    ]
    <div class="field">
      <label for_=name> {View.text(label)} </label>
      {rows > 1
        ? <textarea ref=element id=name name rows readOnly onInput attrs />
        : <input ref=element id=name name readOnly onInput attrs />}
      <p id=problemId class="outcome" role="alert"> {Signal.get(problem)} </p>
    </div>
  }
}

/* Off until the page is live. The browser would send the form itself, and there
   is nobody to receive it. */
module Send = {
  @xote.component
  let make = (~label: string, ~state: Signal.t<Kit.Action.state<Ticket.error>>) => {
    let isLive = Signal.make(false)
    View.onMount(() => Signal.set(isLive, true))
    <button type_="submit" disabled={() => !Signal.get(isLive) || Signal.get(state) == Sending}>
      {View.text(label)}
    </button>
  }
}
