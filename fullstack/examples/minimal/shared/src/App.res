/* The app: one screen at every address. */

open Guestbook

let words = error =>
  switch error {
  | NameMissing => "Who are you?"
  | TextMissing => "Write something."
  }

module Content = {
  @xote.component
  let make = (~page: Kit.Page.t<array<entry>>) => {
    let action = page->Kit.Page.action(Api.commands)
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
      <Kit.Form onSubmit=sign>
        <Kit.Form.Field label="Name" name="name" text=name state />
        <Kit.Form.Field label="Text" name="text" text state />
        <Kit.Form.Button label="Sign" state />
      </Kit.Form>
      <Kit.Outcome state refused=words />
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

let screen = Kit.Screen.make(
  ~title=_ => "Guestbook",
  ~needs=Kit.Needs.ask(Api.entries, ()),
  ~view=page => <Content page />,
)

let app: Kit.App.t = {screen: _ => screen}
