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

/* One of a few. Its choices are those it was made with: a list that changed while
   somebody was choosing would leave them on another choice. Nothing depends on it
   before the form is sent, so it has no signal: read it then, with `chosen`. That
   way what somebody chose before the page was live counts too. */
module Choice = {
  let chosen = element => View.Ref.peek(element)->Option.mapOr("", value)

  @xote.component
  let make = (
    ~id: string,
    ~label: string,
    ~element: View.Ref.t,
    ~choices: array<(string, string)>,
    ~initial: string="",
  ) =>
    <>
      <label for_=id> {View.text(label)} </label>
      <select ref=element id>
        {View.fragment(
          choices->Array.map(((value, words)) =>
            <option value attrs=[("selected", value == initial ? Some("") : None)]>
              {View.text(words)}
            </option>
          ),
        )}
      </select>
    </>
}

/* A `Choice` of priority. */
module PriorityChoice = {
  let choices =
    Ticket.priorities->Array.map(priority => (
      TicketCodec.priorityName(priority),
      TicketText.priority(priority),
    ))
  let chosen = element => TicketCodec.priority.decode(String(Choice.chosen(element)))

  @xote.component
  let make = (~id: string, ~label: string, ~element: View.Ref.t, ~initial: Ticket.priority) =>
    <Choice id label element choices initial={TicketCodec.priorityName(initial)} />
}

/* Every button that sends a command. It submits its form, or else calls `onClick`.
   It is off until the page is live: the browser would send the form itself, and
   there is nobody to receive it. While a command is on its way it only looks and
   reads as off, since a button that is disabled loses the focus. */
module Button = {
  @xote.component
  let make = (
    ~label: string,
    ~state: Signal.t<Kit.Action.state<Ticket.error>>,
    ~class: string="",
    ~onClick: option<unit => unit>=?,
  ) => {
    let isLive = Signal.make(false)
    View.onMount(() => Signal.set(isLive, true))
    let isSending = Computed.make(() => Signal.get(state) == Sending ? "true" : "false")
    <button
      type_={onClick == None ? "submit" : "button"}
      class
      disabled={() => !Signal.get(isLive)}
      attrs=[("aria-disabled", MaybeSignal.reactive(isSending))]
      onClick={_ => onClick->Option.forEach(act => act())}
    >
      {View.text(label)}
    </button>
  }
}
