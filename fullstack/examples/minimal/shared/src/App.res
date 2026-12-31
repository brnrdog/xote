/* The app: one screen at every address. */

open Guestbook

@send external preventDefault: Dom.event => unit = "preventDefault"
@get external value: Dom.element => string = "value"
@set external setValue: (Dom.element, string) => unit = "value"

let words = error =>
  switch error {
  | NameMissing => "Who are you?"
  | TextMissing => "Write something."
  }

module Content = {
  @xote.component
  let make = (~page: Kit.Page.t<array<entry>>) => {
    let action = page->Kit.Page.action(Api.commands)
    let name = View.Ref.make()
    let text = View.Ref.make()
    let read = field => View.Ref.peek(field)->Option.mapOr("", value)
    let submit = event => {
      preventDefault(event)
      let sent = read(text)
      action.run({name: read(name), text: sent}, ~onDone=() =>
        /* What was typed in the meantime stays. */
        if read(text) == sent {
          View.Ref.peek(text)->Option.forEach(setValue(_, ""))
        }
      )
    }
    /* Off until the script runs: nobody receives the form if the browser sends it. */
    let isLive = Signal.make(false)
    View.onMount(() => Signal.set(isLive, true))
    /* An entry never changes or goes, so its place is its key. */
    let numbered = Computed.make(() =>
      Signal.get(page.data)->Array.mapWithIndex((entry, number) => (number, entry))
    )
    <main>
      <h1> {"Guestbook"} </h1>
      <form onSubmit=submit>
        <label>
          {"Name "}
          <input ref=name name="name" />
        </label>
        <label>
          {"Text "}
          <input ref=text name="text" />
        </label>
        <button disabled={() => !Signal.get(isLive)}> {"Sign"} </button>
      </form>
      <Kit.Outcome state=action.state refused=words />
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
