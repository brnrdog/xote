<p>
  <a href="https://xote.dev/">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/banner.svg">
      <source media="(prefers-color-scheme: light)" srcset="docs/banner-light.svg">
      <img src="docs/banner.svg" alt="xote - Fine-grained reactivity for ReScript" width="400" />
    </picture>
  </a>
</p>

<p>
  <a href="https://www.npmjs.com/package/xote"><img src="https://img.shields.io/npm/v/xote" alt="NPM Version" /></a>
  <a href="https://bundlejs.com/?q=xote"><img src="https://img.shields.io/bundlejs/size/xote?label=gzipped" alt="Bundle size (gzip)" /></a>
  <a href="https://xote.dev/"><img src="https://img.shields.io/badge/docs-xote.dev-blue" alt="Documentation" /></a>
</p>

Xote is a small [ReScript](https://rescript-lang.org/) library for building web user interfaces with signals and JSX.

You read a signal inside JSX and that one spot on the page stays up to date. Xote has no virtual DOM and doesn't re-run components: when a signal changes, only the text nodes and attributes that read it update.

- **Fine-grained by default.** With `@xote.component`, each signal read in JSX becomes its own reactive leaf. Elements are built once and keep their DOM identity.
- **Type-safe.** Components, props and state are checked by the ReScript compiler.
- **Small.** One runtime dependency, [rescript-signals](https://github.com/brnrdog/rescript-signals), and separate entry points so you only ship what you import.
- **Included.** Context, async resources with Suspense, error boundaries, portals, refs, a router, server rendering with hydration, MDX, and devtools.

📖 **Documentation: [xote.dev](https://xote.dev/)**

## Quick start

Xote needs a ReScript 12 project and a bundler such as Vite. To start from scratch, run `npm create rescript-app@latest` and pick the Vite template.

```bash
npm install xote
```

Then add these fields to your `rescript.json`:

```json
{
  "dependencies": ["xote"],
  "jsx": { "version": 4, "module": "XoteJSX" },
  "ppx-flags": ["xote/ppx/ppx"],
  "compiler-flags": ["-open Xote"]
}
```

- `"jsx"` compiles JSX with Xote instead of React.
- `"ppx-flags"` turns on `@xote.component`, which lets you read signals directly in JSX. It ships as a prebuilt binary for Linux, macOS and Windows. With pnpm, run `pnpm approve-builds` so its install script can run.
- `"-open Xote"` lets you write `Signal` and `View` instead of `Xote.Signal` and `Xote.View`.

Write a component in `src/Counter.res`:

```rescript
@xote.component
let make = () => {
  let count = Signal.make(0)
  let doubled = Computed.make(() => Signal.get(count) * 2)

  <div>
    <p> {"Count: "} {Signal.get(count)} </p>
    <p> {"Doubled: "} {Signal.get(doubled)} </p>
    <button onClick={_ => Signal.update(count, n => n + 1)}> {"Increment"} </button>
  </div>
}
```

Mount it from `src/Main.res`:

```rescript
View.mountById(<Counter />, "app")
```

Clicking the button updates the two numbers. Nothing else on the page re-renders.

Each ReScript file is a module, so `Counter.res` gives you `<Counter />`. The [Quick start](https://xote.dev/docs/quick-start) guide covers `index.html`, the dev server and troubleshooting.

## Signals

State lives in three primitives from [rescript-signals](https://github.com/brnrdog/rescript-signals), designed to stay close to the [TC39 Signals proposal](https://github.com/tc39/proposal-signals):

```rescript
let count = Signal.make(0)                                   // state
let doubled = Computed.make(() => Signal.get(count) * 2)     // derived state

Effect.run(() => {                                           // side effect
  Console.log2("count is", Signal.get(count))
  None // or Some(cleanup)
})

Signal.set(count, 1)
Signal.update(count, n => n + 1)
Signal.peek(count)                                           // read without subscribing
Signal.batch(() => { /* several writes, one flush */ })
```

Dependencies are tracked automatically: whatever an observer reads with `Signal.get` becomes a dependency, and it's tracked again on every run. Updates are synchronous.

An `Effect.run` started inside a component is disposed when the component is removed. A `Computed` you create yourself stays subscribed to its sources until you call `Computed.dispose`.

## Components

A component is a function annotated with `@xote.component`. Its labeled arguments become its props:

```rescript
// Greeting.res
@xote.component
let make = (~name: string, ~greeting: string="Hello") =>
  <p> {greeting} {", "} {name} {"!"} </p>
```

```rescript
<Greeting name="World" />                  // <p>Hello, World!</p>
<Greeting name="Universe" greeting="Hey" /> // <p>Hey, Universe!</p>
```

A component's body runs once. Everything after that is handled by the reactive leaves in its JSX.

### Children and attributes

Any `{…}` child works without a wrapper. Strings and numbers render as text, a signal read becomes a reactive leaf, `None` renders nothing, and nodes and arrays pass through.

Attributes on HTML elements take a plain value, a signal read, a `Signal.t`, or a `unit => 'a` function:

```rescript
let active = Signal.make(false)

<button
  class={Signal.get(active) ? "on" : "off"}
  onClick={_ => Signal.update(active, v => !v)}>
  {Signal.get(active) ? "On" : "Off"}
</button>
```

An `if` or `switch` in child position re-renders only when its condition changes. The leaves inside each branch stay fine-grained:

```rescript
<div>
  {switch Signal.get(user) {
  | Some(user) => <p> {"Hello, "} {user.name} </p>
  | None => <p> {"Please log in"} </p>
  }}
</div>
```

### Lists

Render lists with `View.For`. Pass `by` to key items, so rows keep their DOM and state when the list is reordered. Use `View.KeyedFor` when you want a missing key to be a compile error.

```rescript
type todo = {id: string, title: string}

let todos = Signal.make([{id: "1", title: "Write docs"}, {id: "2", title: "Ship"}])

<ul>
  <View.For
    each={MaybeSignal.reactive(todos)}
    by={todo => todo.id}
    render={todo => <li> {todo.title} </li>}
  />
</ul>
```

`View.Show`, `View.Maybe` and `View.Value` cover the other control-flow cases: a boolean, an `option`, and any value that re-renders as a whole.

### Static or reactive props

Props with a declared type, such as those of `View.For`, `View.Show` and your own components, take a `MaybeSignal.t<'a>`. The caller decides whether the value is fixed or follows a signal:

```rescript
// Badge.res
@xote.component
let make = (~tone: MaybeSignal.t<string>=MaybeSignal.static("neutral"), ~children: View.node) =>
  <span class={() => "badge badge-" ++ MaybeSignal.get(tone)}> {children} </span>
```

```rescript
let tone = Signal.make("success")

<Badge tone={MaybeSignal.reactive(tone)}> {"Live"} </Badge>
<Badge tone={MaybeSignal.static("warning")}> {"Fixed"} </Badge>
```

Build one with `MaybeSignal.static`, `MaybeSignal.reactive` or `MaybeSignal.computed(() => …)`. Read it with `MaybeSignal.get`.

> `Prop` is the deprecated name for `MaybeSignal`. Migrating is a rename: `Prop.static` becomes `MaybeSignal.static`, and `Prop.signal` and `Prop.reactive` become `MaybeSignal.reactive`.

### Keep signal reads visible

`@xote.component` finds signal reads by looking at your source. It follows `Signal.get`, `MaybeSignal.get`, aliases, and helpers defined in the same file. It can't see inside a function from another module, so a leaf like that renders once and never updates. Wrap it in a thunk to make it reactive:

```rescript
<p> {Store.waitingCount(store)} </p>       // renders once
<p> {() => Store.waitingCount(store)} </p> // stays up to date
```

The same goes for a read hoisted into a `let` before the JSX. In development, Xote logs a warning with the file and line of any leaf that reads a signal this way. See [`ppx/README.md`](ppx/README.md#hidden-reads) for the full rules.

## More features

Each of these has a guide on [xote.dev](https://xote.dev/docs).

| Feature | What it gives you | Guide |
| --- | --- | --- |
| **Refs and lifecycle** | `View.Ref`, `View.onMount` and `View.onCleanup` for DOM access and setup that waits until the element is in the document | [Lifecycle](https://xote.dev/docs/learn/lifecycle) |
| **Context** | `Context.make`, `<Context.Provider>` and `Context.use` to pass values down a subtree | [Context](https://xote.dev/docs/learn/context) |
| **Async data** | `Resource.make` turns a fetch into a signal of `Pending \| Ready \| Refreshing \| Failed`. `<View.Suspense>` shows a fallback until the first load | [Async data](https://xote.dev/docs/learn/async-data) |
| **Error boundaries** | `<View.ErrorBoundary>` catches failures in its subtree, renders a fallback, and can retry | [Rendering](https://xote.dev/docs/learn/rendering) |
| **Portals** | `<View.Portal>` renders modals and tooltips into `document.body` or another element | [Rendering](https://xote.dev/docs/learn/rendering) |
| **Routing** | `Router.routes` with `/users/:id` patterns, `<Router.Link>`, base paths and scroll restoration | [Routing](https://xote.dev/docs/learn/routing) |
| **Server rendering** | `SSR.renderDocument`, state transfer with `SSRState.signal`, and `Hydration.hydrateById` that reuses the server's DOM | [Server rendering](https://xote.dev/docs/advanced/ssr) |
| **MDX** | Use Xote components in MDX content | [MDX](https://xote.dev/docs/advanced/mdx-support) |
| **Devtools** | `DevtoolsPanel.mount()` adds an in-page panel (toggle with Ctrl+Shift+X) showing the signal graph, an update timeline and diagnostics | [`src/DevtoolsPanel.resi`](src/DevtoolsPanel.resi) |

Here is how a few of them fit together:

```rescript
// UserPage.res
@xote.component
let make = (~id: string) => {
  let user = Resource.make(() => Api.fetchUser(id))

  <View.Suspense fallback={<p> {"Loading…"} </p>}>
    <h1>
      {switch Signal.get(user) {
      | Ready(user) | Refreshing(user) => user.name
      | Failed(_) => "Could not load the user"
      | Pending => ""
      }}
    </h1>
  </View.Suspense>
}
```

```rescript
// App.res
@xote.component
let make = () =>
  <>
    <nav>
      <Router.Link to="/"> {"Home"} </Router.Link>
      <Router.Link to="/users/1"> {"Ada"} </Router.Link>
    </nav>
    {Router.routes([
      {pattern: "/", render: _ => <Home />},
      {pattern: "/users/:id", render: params => <UserPage id={params->Dict.getUnsafe("id")} />},
    ])}
  </>
```

```rescript
// Main.res
Router.init()
View.mountById(<App />, "app")
```

## Without the PPX

`@xote.component` is the recommended way to write components, but a few of its details are still settling (see [Not settled yet](ppx/README.md#not-settled-yet)). You can leave out `ppx-flags` and use ReScript's own `@jsx.component`. In that case, make reactive values explicit with a thunk or a value component:

```rescript
@jsx.component
let make = () => {
  let count = Signal.make(0)

  <div>
    <p> {View.text("Count: ")} <View.Int> {count} </View.Int> </p>
    <button onClick={_ => Signal.update(count, n => n + 1)}> {View.text("Increment")} </button>
  </div>
}
```

`View.tracked(() => …)` wraps a block that reads several signals and re-renders it as a whole when any of them changes.

## Using Xote from JavaScript

The compiled package also works from plain JavaScript. Build nodes with `View.element(tag, attrs, events, children)`:

```js
import { Signal, View } from "xote/client";

const count = Signal.make(0);

const app = View.element("div", [], [], [
  View.element("p", [], [], [
    View.text("Count: "),
    View.signalText(() => String(Signal.get(count))),
  ]),
  View.element("button", [], [["click", () => Signal.update(count, n => n + 1)]], [
    View.text("Increment"),
  ]),
]);

View.mountById(app, "app");
```

Each feature has its own entry point, so a bundle includes only what it imports:

| Entry | Contents |
| --- | --- |
| `xote`, `xote/client` | Signals, `View`, `Html`, JSX runtime, `MaybeSignal`, `Context`, `Resource` |
| `xote/router` | `Router`, `Route` |
| `xote/ssr` | `SSR`, `SSRState`, `SSRContext` |
| `xote/hydration` | `Hydration` |
| `xote/mdx` | MDX integration |
| `xote/devtools` | `Devtools`, `DevtoolsPanel` |

See [Using from JavaScript](https://xote.dev/docs/javascript) for more.

## Docs for coding agents

Every page on [xote.dev](https://xote.dev/docs) also has an agent version, with rules, anti-patterns and verified examples. Switch to it from the page header or add `?layer=agent` to the URL. The site also serves Markdown copies of each page and an index at [`/llms.txt`](https://xote.dev/llms.txt).

The npm package includes [`AGENTS.md`](AGENTS.md), the full reference for the architecture and API. The public API is exactly what the `.resi` files in [`src/`](src) declare.

## Benchmarks

The [`benchmarks/`](benchmarks) directory runs the same keyed-list table app in Xote, React, Vue and SolidJS, with identical DOM and data, each written the way its library recommends. The table shows the median of 15 iterations on Chromium 141 and a 4-core Xeon. Lower is better, and the fastest is in bold. These numbers come from one machine and re-runs move individual results by 10–25%, so only the large gaps are meaningful.

| | Xote | React | Vue | Solid |
| --- | ---: | ---: | ---: | ---: |
| **Updating an existing list** | | | | |
| Update every 10th row (ms) | 6.5 | 11.2 | 9.1 | **5.8** |
| Select a row (ms) | **0.6** | 5.2 | 2.1 | 0.9 |
| Swap two rows (ms) | 5.6 | 64.1 | 8.1 | **5.2** |
| **Building and tearing down** | | | | |
| Create 1,000 rows (ms) | 53.5 | 58.2 | 55.1 | **49.3** |
| Create 10,000 rows (ms) | 734.7 | 1023.1 | 797.6 | **664.3** |
| Clear 10,000 rows (ms) | 76.1 | 108.0 | 90.4 | **66.1** |
| **Startup, size, memory** | | | | |
| Time to first render (ms) | **19.2** | 40.0 | 25.4 | 19.5 |
| App bundle, gzipped (KB) | 10.4 | 66.9 | 24.1 | **5.5** |
| Heap at 10,000 rows (MB) | 13.1 | 20.3 | 19.0 | **12.3** |

Methodology and full results are in [`benchmarks/README.md`](benchmarks/README.md) and [`benchmarks/results/RESULTS.md`](benchmarks/results/RESULTS.md). See also the [React](https://xote.dev/docs/comparisons/react) and [SolidJS](https://xote.dev/docs/comparisons/solidjs) comparisons.

## Contributing

[`AGENTS.md`](AGENTS.md) covers the architecture, development commands and test suites. In short:

```bash
npm install
```

```bash
npm test
```

Releases are automated with semantic-release. See [docs/RELEASING.md](docs/RELEASING.md) for the stable and beta channels.

## License

[LGPL v3](LICENSE)
