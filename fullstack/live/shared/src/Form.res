/***
The parts of a form that sends a command.

```rescript
let text = Signal.make("")
let save = () => action.run(Rename({title: Signal.peek(text)}), ~onDone=() => Signal.set(text, ""))

<Live.Form onSubmit=save>
  <Live.Form.Field label="Title" name="title" text state=action.state />
  <Live.Form.Button label="Save" state=action.state />
</Live.Form>
<Live.Outcome state=action.state refused=NoteText.error />
```

A page can be used before its script runs. What somebody typed or chose by then is
kept, and buttons are off, because the browser would send the form itself and nobody
receives it. For the same reason a form that has to work without a script, such as
signing in, is a plain `<form method="post">` and not one of these.
*/

%%private(
  @send external preventDefault: Dom.event => unit = "preventDefault"
  @get external value: Dom.element => string = "value"
  @set external setValue: (Dom.element, string) => unit = "value"

  /* A signal and an element follow each other. This starts with what is in the
   element once the page is live: a bound `value` would wipe what was typed before. */
  let follow = (element, ~read: string => unit, ~write: unit => option<string>) =>
    View.onMount(() =>
      View.Ref.peek(element)->Option.forEach(element => {
        read(value(element))
        Effect.run(
          () => {
            write()->Option.forEach(
              text =>
                if value(element) != text {
                  setValue(element, text)
                },
            )
            None
          },
        )
      })
    )

  let isSending = (state: option<Signal.t<Action.state<'error>>>) =>
    state->Option.mapOr(false, state => Signal.get(state) == Sending)

  let attributes = attrs =>
    attrs->Array.map(((name, value)) => (name, MaybeSignal.reactive(Computed.make(value))))
)

/** For attributes that have no prop here, such as `aria-label`. */
type attrs = array<(string, unit => string)>

type props = {
  onSubmit: unit => unit,
  class?: string,
  /** To make a form go away. A condition around it would wipe what is typed. */
  hidden?: unit => bool,
  children: View.node,
}
let make = ({onSubmit, ?class, ?hidden, children}) =>
  <form
    ?class
    ?hidden
    onSubmit={event => {
      preventDefault(event)
      onSubmit()
    }}
  >
    {children}
  </form>

/** A text field alone, for when `Field` does not fit. Give it an `aria-label`. */
module Input = {
  type props<'error> = {
    /** Also its id, so no two on a page have the same. */
    name: string,
    text: Signal.t<string>,
    /** With it, the text cannot be changed while a command is on its way. */
    state?: Signal.t<Action.state<'error>>,
    /** More than one makes it a `<textarea>`. */
    rows?: int,
    attrs?: attrs,
    element?: View.Ref.t,
  }
  let make = ({name, text, ?state, ?rows, ?attrs, ?element}) => {
    let element = element->Option.getOr(View.Ref.make())
    element->follow(
      ~read=typed =>
        if typed != "" {
          Signal.set(text, typed)
        },
      ~write=() => Some(Signal.get(text)),
    )
    let readOnly = () => isSending(state)
    let onInput = _ =>
      View.Ref.peek(element)->Option.forEach(element => Signal.set(text, value(element)))
    let attrs = attributes(attrs->Option.getOr([]))
    switch rows {
    | Some(rows) if rows > 1 => <textarea ref=element id=name name rows readOnly onInput attrs />
    | _ => <input ref=element id=name name readOnly onInput attrs />
    }
  }
}

/** A label, a text field, and what is wrong with the text. */
module Field = {
  type props<'error> = {
    label: string,
    name: string,
    text: Signal.t<string>,
    state?: Signal.t<Action.state<'error>>,
    /** Empty when nothing is. */
    problem?: unit => string,
    rows?: int,
    attrs?: attrs,
  }
  let make = ({label, name, text, ?state, ?problem, ?rows, ?attrs}) => {
    let attrs = attrs->Option.getOr([])
    let problemId = `${name}-problem`
    let (attrs, problem) = switch problem {
    | None => (attrs, View.null())
    | Some(problem) => (
        [
          ("aria-describedby", () => problemId),
          ("aria-invalid", () => problem() == "" ? "false" : "true"),
          ...attrs,
        ],
        <p id=problemId class="outcome" role="alert"> {View.signalText(problem)} </p>,
      )
    }
    <div class="field">
      <label for_=name> {View.text(label ++ " ")} </label>
      <Input name text ?state ?rows attrs />
      {problem}
    </div>
  }
}

/**
A label and a `<select>`. The choices are those it was made with: a list that changed
while somebody was choosing would leave them on another one.
*/
module Choice = {
  type props<'value> = {
    label: string,
    name: string,
    choices: array<('value, string)>,
    chosen: Signal.t<'value>,
  }
  let make = ({label, name, choices, chosen}) => {
    let element = View.Ref.make()
    let placeOf = value => choices->Array.findIndex(((other, _)) => other == value)
    element->follow(
      ~read=place =>
        Int.fromString(place)
        ->Option.flatMap(place => choices[place])
        ->Option.forEach(((value, _)) => Signal.set(chosen, value)),
      ~write=() =>
        switch placeOf(Signal.get(chosen)) {
        | -1 => None
        | place => Some(Int.toString(place))
        },
    )
    let onChange = _ =>
      View.Ref.peek(element)
      ->Option.flatMap(element => Int.fromString(value(element)))
      ->Option.flatMap(place => choices[place])
      ->Option.forEach(((value, _)) => Signal.set(chosen, value))
    let atFirst = placeOf(Signal.peek(chosen))
    <div class="field">
      <label for_=name> {View.text(label ++ " ")} </label>
      <select ref=element id=name name onChange>
        {View.fragment(
          choices->Array.mapWithIndex(((_, words), place) =>
            <option
              value={Int.toString(place)} attrs=[("selected", place == atFirst ? Some("") : None)]
            >
              {View.text(words)}
            </option>
          ),
        )}
      </select>
    </div>
  }
}

/**
Every button that sends a command. It submits its form, or else calls `onClick`.
With `state` it says so to a screen reader while a command is on its way, and still
works: see `Action`.
*/
module Button = {
  type props<'error> = {
    label: string,
    state?: Signal.t<Action.state<'error>>,
    class?: string,
    hidden?: unit => bool,
    onClick?: unit => unit,
    attrs?: attrs,
  }
  let make = ({label, ?state, ?class, ?hidden, ?onClick, ?attrs}) => {
    let isLive = Signal.make(false)
    View.onMount(() => Signal.set(isLive, true))
    <button
      type_={onClick == None ? "submit" : "button"}
      ?class
      ?hidden
      disabled={() => !Signal.get(isLive)}
      attrs={attributes(
        [("aria-busy", () => isSending(state) ? "true" : "false"), ...attrs->Option.getOr([])],
      )}
      onClick={_ => onClick->Option.forEach(act => act())}
    >
      {View.text(label)}
    </button>
  }
}
