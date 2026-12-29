# AGENTS.md

Xote is a lightweight UI library for ReScript: signals for state, JSX for components, and no virtual DOM. It uses [rescript-signals](https://brnrdog.github.io/rescript-signals) for its reactive primitives.

This file is short on purpose. Coding tools load it whole, and it ships in the npm package, so every line is paid for in every conversation, also in apps that only use Xote. Keep it under 10 KB and put detail in a page under `docs/agents/`.

- Building an app with Xote? Read the next section and nothing else here.
- Changing Xote itself? Go to [Working on this repository](#working-on-this-repository).

## Using Xote in an app

`rescript.json` needs `"dependencies": ["xote"]`, `"jsx": {"version": 4, "module": "XoteJSX"}`, `"ppx-flags": ["xote/ppx/ppx"]` and `"compiler-flags": ["-open Xote"]`.

A component body runs **once**. Only the places in the JSX that read a signal update.

```rescript
@xote.component
let make = (~items: Signal.t<array<item>>) => {
  let open_ = Signal.make(false)
  let count = Computed.make(() => Signal.get(items)->Array.length)
  <section>
    <button type_="button" ariaExpanded=open_ onClick={_ => Signal.update(open_, value => !value)}>
      {"Items: "} {Signal.get(count)}
    </button>
    {if Signal.get(open_) {
      <ul>
        <View.For
          each={MaybeSignal.reactive(items)}
          by={item => item.id}
          render={item => <li> {item.name} </li>}
        />
      </ul>
    } else {
      View.null()
    }}
  </section>
}
```

- Read with `Signal.get` **inside the JSX**. `let label = Signal.get(name)` above it is read once and never updates.
- In event handlers use `Signal.peek`, `Signal.set` and `Signal.update`. Group writes with `Signal.batch(() => …)`.
- `Signal.set` compares with `===`: give a signal a new array or record, don't change the old one.
- Derived values are `Computed.make(() => …)`, which is a signal too. Don't copy one signal to another in an effect.
- `Effect.run(() => …)` returns `None`, or `Some(cleanup)`. For the DOM use `View.onMount` and `View.onCleanup`.
- An attribute takes a value, a signal or `() => value`. Props of your own components are passed once: to keep one live, pass the signal itself.
- Attributes without a typed prop go in `attrs=[("aria-current", current)]`. Names differ from HTML where ReScript needs it: `type_`, `for_`, `ariaLabel`.
- `View.For`, `View.Show`, `View.Maybe` and `View.Value` take a `MaybeSignal.t`: `MaybeSignal.reactive(signal)` or `MaybeSignal.static(value)`. Each row of a keyed list has one root element, not a fragment.
- There are no hooks, no `key` for lists, and no `className`.

The exact API of a module is its interface file, `src/<Module>.resi`. Those files are long because of their comments, `src/View.resi` most of all, so search for a name instead of reading one whole. Only what a `.resi` declares is public, and `Runtime*` modules never are. Guides are at <https://xote.dev/docs>, and as plain Markdown at `https://xote.dev/docs/<page>.md`, such as `learn/signals`.

## Working on this repository

The pages below are in the [repository](https://github.com/brnrdog/xote/tree/main/docs/agents), not in the npm package. Open the one your change needs:

| Page | Read it before you |
| --- | --- |
| [`docs/agents/development.md`](docs/agents/development.md) | Run the tests, benchmarks, devtools or docs site, or look for the file to edit |
| [`docs/agents/public-api.md`](docs/agents/public-api.md) | Add, change or remove anything a `.resi` or a package entry exposes. Says what each module does |
| [`docs/agents/reactivity.md`](docs/agents/reactivity.md) | Touch rendering, ownership, lists, templates, context, suspense, portals or error boundaries. Lists the known limitations |
| [`docs/agents/components.md`](docs/agents/components.md) | Touch JSX, the PPX, attributes, the router, SSR or hydration |
| [`docs/agents/patterns.md`](docs/agents/patterns.md) | Write an example or a test in the function-based API or JSX |

[`docs/TECHNICAL_OVERVIEW.md`](docs/TECHNICAL_OVERVIEW.md) explains the architecture at length, and [`docs/RELEASING.md`](docs/RELEASING.md) how a release is made. `examples/ssr/` is a full SSR and hydration setup.

### Commands

| Command | What it does |
| --- | --- |
| `npm run res:build` | Compile ReScript. Always first |
| `npm test` | Compile, run every suite, then both checks of the public API |
| `npm run test:exports` | Compare the exports of each public module with their snapshot |
| `npm run test:boundary` | Compile a consumer package against what would be published |
| `npm run build` | Build `dist/` |
| `npm run ppx:test` | Test the PPX, and `View.child` or `View.tracked`. Needs `ocamlopt` |

### Rules

- Edit `.res` files. The `.res.mjs` files are generated.
- The public API is what the `.resi` files in `src/` declare. Widening one is an API change, and something reachable is marked `@deprecated` first and deleted in the next major release.
- `Runtime*` modules are internal. A public module uses them and never re-exports them.
- Whatever the renderer creates for a row has to be created while that row's owner is current (`RuntimeOwner.runWithOwner`), or nothing disposes it.
- Write `%raw` as a function literal that names nothing around it. The compiler renames bindings.
- Comments are `/* */`. Follow the patterns that are there.
- Commits follow [Conventional Commits](https://www.conventionalcommits.org), because releases are worked out from them.
- When behaviour changes, correct the page above that describes it in the same change. Each fact lives in one place.
