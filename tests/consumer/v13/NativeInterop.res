/* A downstream binding can describe the same native classes independently. */
module Browser = {
  @instanceOf("EventTarget")
  type eventTarget
  @instanceOf("Node")
  type node = private eventTarget
  @instanceOf("Element")
  type element = private node
  @instanceOf("Event")
  type event

  @val @scope("document")
  external getElementById: string => Nullable.t<element> = "getElementById"
  @set external setInnerHTML: (element, string) => unit = "innerHTML"
  @get external textContent: element => string = "textContent"
  @send external querySelector: (element, string) => Nullable.t<element> = "querySelector"
  @send external click: element => unit = "click"
}

let onClick = count => (_: Browser.event) => Signal.update(count, n => n + 1)

module Counter = {
  @jsx.component
  let make = (~count) =>
    <div>
      <button onClick={(onClick(count) :> DomTypes.event => unit)}> {View.text("Add")} </button>
      <p> {View.signalText(() => Int.toString(Signal.get(count)))} </p>
    </div>
}

let counter = count => <Counter count />

/* The v13 compiler's component identity must preserve generalized props. */
module ShowValue = {
  @jsx.component
  let make = (~value, ~render) => render(value)
}

let showInt = <ShowValue value=1 render={n => View.text(Int.toString(n))} />
let showString = <ShowValue value="one" render={View.text} />

let run = () => {
  let target = Browser.getElementById("root")->Nullable.getOrThrow
  let root = (target :> DomTypes.node)
  let count = Signal.make(0)
  View.mount(counter(count), root)
  let click = () => Browser.querySelector(target, "button")->Nullable.getOrThrow->Browser.click
  let text = () => Browser.querySelector(target, "p")->Nullable.getOrThrow->Browser.textContent
  click()
  if text() !== "1" {
    panic("Mounted counter did not update")
  }

  let component = () => counter(count)
  let markup = SSR.renderToString(component)
  target->Browser.setInnerHTML(markup)
  Hydration.hydrate(component, root)
  click()
  if text() !== "2" {
    panic("Hydrated counter did not update")
  }
}
