# Common patterns

Code for everyday use, with the function-based API and with JSX. Part of the guide that starts in [`AGENTS.md`](../../AGENTS.md).

## Creating reactive state
```rescript
let count = Signal.make(0)
let doubled = Computed.make(() => Signal.get(count) * 2)

// Access computed value
Console.log(Signal.get(doubled)) // 0

// Named primitives for debugging
let userCount = Signal.make(0, ~name="userCount")
let total = Computed.make(() => Signal.get(price) * Signal.get(qty), ~name="orderTotal")

// Custom equality (e.g. deep compare for records)
type point = {x: int, y: int}
let position = Signal.make({x: 0, y: 0}, ~equals=(a, b) => a.x === b.x && a.y === b.y)
let translated = Computed.make(
  () => {x: Signal.get(position).x + 1, y: Signal.get(position).y},
  ~equals=(a, b) => a.x === b.x && a.y === b.y,
)

// Forced detach - unlinks the computed from the signals it depends on.
// Rarely needed: a computed detaches by itself when it loses its last subscriber.
Computed.dispose(doubled)
```

## Batching and untracked reads
```rescript
// Coalesce multiple updates so effects only run once
Signal.batch(() => {
  Signal.set(firstName, "Ada")
  Signal.set(lastName, "Lovelace")
})

// Nested batch that returns a value
let count = Signal.batch(() => {
  Signal.update(items, arr => Array.concat(arr, [newItem]))
  Signal.peek(items)->Array.length
})

// Untracked reads inside an observer
Effect.run(() => {
  let current = Signal.get(source)                    // tracked
  let config = Signal.untrack(() => Signal.get(cfg))  // not tracked
  render(current, config)
  None
})
```

## Event handlers
```rescript
let increment = (_evt: Xote.DomTypes.event) => Signal.update(count, n => n + 1)
```

## Effects with cleanup
```rescript
// Effect without cleanup
Effect.run(() => {
  Console.log(Signal.get(count))
  None
})

// Effect with cleanup (e.g., timer)
Effect.run(() => {
  let timerId = setInterval(() => Console.log("Tick"), 1000)

  Some(() => {
    clearInterval(timerId)
  })
})
```

## Text nodes
```rescript
// Static text
View.text("Hello")

// Reactive text (auto-updates)
View.signalText(() => Signal.get(count)->Int.toString)

// Type-specific helpers
View.signalInt(() => Signal.get(count))
View.signalFloat(() => Signal.get(price))
View.int(42)
View.float(3.14)
```

## Attributes
```rescript
// Static
View.attr("class", "btn btn-primary")

// Reactive from signal
let className = Signal.make("btn-primary")
View.signalAttr("class", className)

// Reactive from computation
View.computedAttr("class", () =>
  Signal.get(isActive) ? "active" : "inactive"
)

// Mixing static and reactive
Html.button(
  ~attrs=[
    View.attr("type", "button"),
    View.computedAttr("class", () =>
      Signal.get(isActive) ? "active" : "inactive"
    )
  ],
  ()
)

// Optional: None removes the attribute instead of writing a value.
// Presence-based styling ([data-checked], [data-open]) needs the removal.
Html.button(
  ~attrs=[
    View.optionalComputedAttr("data-checked", () =>
      Signal.get(isChecked) ? Some("") : None
    ),
    View.optionalAttr("aria-describedby", descriptionId),  // option<string>
  ],
  ()
)
```

## Auto-tracked blocks
```rescript
/* Every signal read inside the body subscribes the block automatically —
   no thunk-per-binding. The block re-evaluates and replaces its children
   wholesale (no diffing) when any dependency changes, so keep tracked
   blocks small and use eachWithKey/For for lists. */
View.tracked(() =>
  if Signal.get(loggedIn) {
    Html.p(~children=[View.text("Hello, " ++ Signal.get(name))], ())
  } else {
    View.text("Please log in")
  }
)
```
Dependencies are re-discovered on every run, so conditional reads work: above, `name` is only tracked while `loggedIn` is true. `tracked` lowers to `SignalFragment` + `Computed`, so SSR markers and hydration work unchanged.

## Lists
```rescript
// Simple list (re-renders all items on change)
let items = Signal.make([1, 2, 3])
View.each(items, item => View.text(Int.toString(item)))

// Keyed list (efficient reconciliation)
type todo = { id: string, text: string }
let todos = Signal.make([{ id: "1", text: "Buy milk" }])
View.eachWithKey(
  todos,
  todo => todo.id,
  todo => Html.li(~children=[View.text(todo.text)], ())
)
```

## JSX Syntax

### Basic JSX elements
```rescript
<div class="container">
  {View.text("Hello")}
</div>

// With events
<button onClick={handleClick}>
  {View.text("Click me")}
</button>

// Input with reactive value
<input
  type_="text"
  value={Signal.peek(inputValue)}
  onInput={handleInput}
/>
```

### Attributes without a typed prop (`attrs`)

```rescript
// Untyped entries — same values as any other JSX attribute
<div role="tablist" attrs=[("aria-controls", "panel-1"), ("aria-orientation", "horizontal")]>
  ...
</div>

// View.attrValue entries — typed, and the way to mix static and reactive
<button
  role="switch"
  attrs=[
    View.attr("aria-controls", panelId),
    View.computedAttr("aria-checked", () => Signal.get(checked) ? "true" : "false"),
    // present as `data-checked` only while checked, so [data-checked] matches
    View.optionalComputedAttr("data-checked", () => Signal.get(checked) ? Some("") : None),
  ]>
  {View.text("Toggle")}
</button>
```

`attrs` is merged after the typed props, so `<div class="a" attrs=[("class", "b")] />`
renders `class="b"` once.

### Static-or-reactive values with MaybeSignal
Built-in element attributes and `View.Text`/`Int`/`Float`/`Bool` are untyped and
accept anything, so no wrapper is needed there:

```rescript
<div class="container"> {View.text("Static class")} </div>
<div class={classSignal}> {View.text("Reactive class")} </div>
<div class={() => Signal.get(isActive) ? "on" : "off"}> {View.text("Derived")} </div>
```

Props with a declared type take a `MaybeSignal.t`, and that is where the wrapper
earns its keep — `View.Show`, `View.For`, `View.Maybe`, `View.Value`, and any
component you write:

```rescript
<View.Show when_={MaybeSignal.reactive(isReady)}> ... </View.Show>
<View.For each={MaybeSignal.static(["Draft", "Ship"])} render={...} />

@jsx.component
let make = (~className: MaybeSignal.t<string>=MaybeSignal.static("badge"), ~children) =>
  <span class={className}> {children} </span>
```

`MaybeSignal` is not prop-specific — use it for any static-or-reactive input:

```rescript
let label: MaybeSignal.t<string> = MaybeSignal.reactive(nameSignal)
let title = MaybeSignal.computed(() => Signal.get(first) ++ " " ++ Signal.get(last))

MaybeSignal.get(label)          // tracked read
MaybeSignal.peek(label)         // untracked read
MaybeSignal.map(label, String.toUpperCase) // stays static if the input was static
MaybeSignal.fold(label, ~static=v => v, ~reactive=Signal.peek) // one total branch
MaybeSignal.toSignal(label)     // option<Signal.t<string>>; None for a Static input
MaybeSignal.ofUnknown(anything) // coercion for untyped input (raw / signal / thunk / t)
```

> `Prop` is the deprecated predecessor of `MaybeSignal`. It still works (`Prop.t`
> is a type alias of `MaybeSignal.t`) but emits deprecation warnings.

### Router with JSX
```rescript
// Initialize router
Router.init(~basePath="/my-app", ())

// JSX Link component
<Router.Link to="/about" class="nav-link">
  {View.text("About")}
</Router.Link>

// Route matching
Router.routes([
  { pattern: "/", render: _ => <HomePage /> },
  { pattern: "/about", render: _ => <AboutPage /> },
  { pattern: "/users/:id", render: params =>
    <UserPage id={params->Dict.get("id")->Option.getOr("")} />
  },
])
```

## SSR Example
```rescript
// Shared component (runs on both server and client)
let app = () => {
  let count = SSRState.signal("count", 0, SSRState.Codec.int)

  <div>
    <p> {View.signalInt(() => Signal.get(count))} </p>
    <button onClick={_ => Signal.update(count, n => n + 1)}>
      {View.text("+")}
    </button>
  </div>
}

// Server
let html = SSR.renderDocument(
  ~scripts=["/client.js"],
  ~stateScript=SSRState.generateScript(),
  app
)

// Client
Hydration.hydrateById(app, "root")
```
