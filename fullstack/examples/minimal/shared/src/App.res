/* The app: one screen at every address. */

open Guestbook

let words = error =>
  switch error {
  | NameMissing => "Who are you?"
  | TextMissing => "Write something."
  }

module Content = {
  @xote.component
  let make = (~page: Live.Page.t<array<entry>>) => {
    let action = page->Live.Page.action(Api.commands)
    let {state} = action
    let name = Signal.make("")
    let text = Signal.make("")
    let sign = () =>
      action.run({name: Signal.peek(name), text: Signal.peek(text)}, ~onDone=() =>
        Signal.set(text, "")
      )
    /* An entry never changes or goes, so its place is its key. */
    let numbered = Computed.make(() =>
      Signal.get(page.data)->Array.mapWithIndex((entry, number) => (number, entry))
    )
    <main>
      <h1> {"Guestbook"} </h1>
      <Live.Form onSubmit=sign>
        <Live.Form.Field label="Name" name="name" text=name state />
        <Live.Form.Field label="Text" name="text" text state />
        <Live.Form.Button label="Sign" state />
      </Live.Form>
      <Live.Outcome state refused=words />
      <ul>
        <View.For
          each={MaybeSignal.reactive(numbered)}
          by={((number, _)) => Int.toString(number)}
          render={((_, {name, text})) => <li> {View.text(`${name}: ${text}`)} </li>}
        />
      </ul>
    </main>
  }
}

let screen = Live.Screen.make(
  ~title=_ => "Guestbook",
  ~needs=Live.Needs.ask(Api.entries, ()),
  ~view=page => <Content page />,
)

let app: Live.App.t = {screen: _ => screen}
