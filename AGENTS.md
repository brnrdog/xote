# AGENTS.md

This is the primary reference for both AI coding agents and human contributors working on this repository. It covers the project architecture, module APIs, reactivity model, common patterns, and agent-specific workflow guidance.

> **Note:** `CLAUDE.md` exists only to point Claude Code here. This file (`AGENTS.md`) is the single source of truth — keep it up to date and avoid duplicating its content elsewhere.

## Project Overview

Xote is a lightweight UI library for ReScript that combines fine-grained reactivity with a minimal component system. It uses [rescript-signals](https://brnrdog.github.io/rescript-signals) for reactive primitives and provides declarative components with JSX support, server-side rendering, and client-side hydration.

## Development Commands

### ReScript Compilation
- `npm run res:build` - Compile ReScript to JavaScript
- `npm run res:clean` - Clean compiled ReScript files
- `npm run res:dev` - Watch mode for ReScript compilation

### Build & Development
- `npm run dev` - Start Vite dev server
- `npm run build` - Build library with Vite (outputs to `dist/`)
- `npm run preview` - Preview production build

### Testing
- `npm run test` - Compile ReScript, run the zekr suites, then the two public API guardrails. Tests are built on the [zekr](https://www.npmjs.com/package/zekr) framework (see `tests/Tests.res`; suites with asynchronous tests run from `tests/AsyncTests.res`, a separate entry because zekr's synchronous runner ends the process) and include snapshot fixtures under `tests/__snapshots__/`.
- `npm run test:exports` - Assert the JS export surface of each public module matches its snapshot.
- `npm run test:boundary` - Compile `tests/consumer` against a staged copy of the publishable package to check the public API boundary from outside.

### PPX (`@xote.component`)
- `npm run ppx:build` - Compile the native PPX binary from `ppx/ppx.ml` (needs `ocamlopt`)
- `npm run ppx:test` - Build the PPX and run the end-to-end example verification (`ppx/example/`, jsdom)

### Devtools (`xote-lens`)
- `lens/` is the `xote-lens` package: a CLI and an MCP server over `Xote.Devtools`. It renders a component headlessly (jsdom), drives it with `--act`, and reports what each interaction wrote, ran and changed, with `why` chains and diagnostics. Its README lists every command.
- `npm run lens:test` - Build the ppx, link this repo into `lens/test/fixture`, and drive it through the CLI and the MCP server (needs `ocamlopt`).
- From inside any Xote project: `node <repo>/lens/bin/xote-lens.mjs render Counter --act "click #inc" --why "#value"`.

### Benchmarks
- `benchmarks/` holds a keyed-list benchmark that runs the same app in Xote, React, Vue and SolidJS and measures operation latency, startup, memory and payload. It is a self-contained npm project with its own `package.json`; see `benchmarks/README.md` for how to run it and `benchmarks/results/RESULTS.md` for the latest numbers.
- The Xote implementation (`benchmarks/apps/xote/BenchApp.res`) is compiled by the root ReScript project — `benchmarks/apps/xote` is listed in `rescript.json` `sources` as a dev directory, so `npm run res:build` covers it.
- CI runs the suite **only on pull requests carrying the `benchmark` label** (`.github/workflows/benchmark.yml`) and posts a `main` vs PR comment rendered by `scripts/benchmark-report.mjs`. Adding the label to an open PR starts the run — the workflow listens for `labeled` as well as pushes. It builds the PR's benchmark app against both libraries so only `src/` differs between the two columns, and runs them interleaved in one browser — see `benchmarks/README.md` for why position in the schedule would otherwise dominate the result.

### Documentation
- `npm run docs:start` - Start documentation site
- `npm run docs:build` - Build documentation site
- `npm run docs:serve` - Serve built documentation site

Note: the docs site is a real PPX consumer — its `res:build` compiles the PPX first, so building `docs-website/` locally requires `ocamlopt` on the `PATH` (any recent OCaml; CI uses 4.14 via apt `ocaml-nox`).

Docs pages are registered in one place, `docs-website/docs.pages.mjs`: each entry gives the page's sidebar section, title, URL, MDX file, lead sentence, older URLs that should redirect to it, and agent-layer facts. `scripts/generate-docs-index.mjs` (run by `res:build`) turns it into `src/DocsIndex.res`, which drives the routes, sidebar, previous/next links, the "On this page" list (the MDX's h2/h3 headings) and search (h2–h4); `scripts/prerender.mjs` imports it for the pre-rendered pages, redirect pages, Markdown copies and `/llms.txt`. To add a page, write `src/docs/<File>.mdx` and add an entry; don't hand-write routes or tables of contents. The docs site serves every page in two layers: a short human layer and a complete agent layer, switched in the header (`DocsLayer.res`, remembered per visitor, forced with `?layer=agent`). The agent layer shows the entry's `agent` facts, then the page's agent version when one exists — `src/docs/agent/<File>.mdx`, picked up by file name — and appends its `api` reference MDX. Agent versions are written for coding agents, not copied from the human page: they follow a fixed outline (Summary, Availability, Rules, API, Patterns, Anti-patterns, Edge cases, SSR and hydration, Verify, Related), use the terms defined in the agent-only Glossary page (`src/docs/GlossaryDoc.mdx`), mark features that are only in a pre-release, and use only compiled, verified code. Their heading ids get an `agent-` prefix (a rehype plugin in `vite.config.js`), so a same-page link to `## Rules` is `#agent-rules`. `build:prerender` writes a plain-Markdown copy of each docs page (its agent version when it has one) next to its HTML (`/docs/learn/signals.md`, `/docs/index.md`) and an `/llms.txt` index. Features new in the upcoming release (7.2) are badged for readers: `isNew: true` on a page entry adds a "New" pill in the sidebar and a "New in 7.2" pill on the page title, and `<New />` in MDX (on its own line under a heading, or inline) marks a section or a mention (`src/NewBadge.res` holds the version). Agent pages instead state availability in their Availability section. Docs code samples use the `@xote.component` style (inline `Signal.get`, bare `{…}` children); demos in `src/demos/` are registered by name in `MdxDocs.components`, and the code shown next to a demo must match it. Styling is split between `src/styles.css` (design tokens at the top, MDX content and demo styles) and `src/site.css` (shell, home page, docs layers).

### Build Artifacts
The build process generates:
- `dist/xote.mjs` - ES module
- `dist/xote.cjs` - CommonJS module
- `dist/xote.umd.js` - UMD bundle
- `dist/client.{mjs,cjs}` - client rendering entry
- `dist/router.{mjs,cjs}` - router and route utilities entry
- `dist/ssr.{mjs,cjs}` - SSR, SSR state, and SSR context entry
- `dist/hydration.{mjs,cjs}` - hydration entry
- `dist/mdx.{mjs,cjs}` - optional MDX integration entry
- `dist/devtools.{mjs,cjs}` - devtools entry (`Devtools`, `DevtoolsPanel`)

## Architecture

### Module Structure

The codebase uses ReScript's `namespace: true` setting in `rescript.json`, so every source file in `src/` is automatically scoped under the `Xote` namespace by the compiler. There is no manual `Xote__` prefix and no central `Xote.res` barrel — each module is an independent entry point, which lets bundlers tree-shake at module granularity.

JavaScript package entries are intentionally split by feature:
- `xote` and `xote/client` expose the client rendering core (`View`, `Html`, `XoteJSX`, `MaybeSignal`, the deprecated `Prop` alias, `Context`, `Resource`, `Async`, and signal shims).
- `xote/router` exposes the browser router plus `Route`.
- `xote/ssr` exposes `SSR`, `SSRState`, and `SSRContext`.
- `xote/hydration` exposes hydration only.
- `xote/mdx` exposes the optional MDX integration.
- `xote/devtools` exposes `Devtools` and `DevtoolsPanel`. No other entry imports it; only the guarded instrumentation points ship in client bundles.

The root `xote` entry is client-focused and does not export router, SSR, hydration, or MDX. Direct source/module subpaths remain available where listed in `package.json`. There is no catch-all `./src/*` export: `package.json` names one `./src/<Module>.res.mjs` entry per public module, so `import "xote/src/RuntimeDom.res.mjs"` fails to resolve even though the ReScript module is reachable.

### Public API Boundary

**The public API is what the `.resi` interface files in `src/` declare. Nothing else.**

Twenty modules are public: `View`, `Html`, `XoteJSX`, `MaybeSignal`, `Prop`, `Route`, `Router`, `SSR`, `SSRContext`, `SSRState`, `Hydration`, `Mdx`, `Signal`, `Computed`, `Effect`, `Async`, `Context`, `Resource`, `Devtools`, `DevtoolsPanel`. All of them except `XoteJSX` ship a `.resi` that lists exactly the values, types and nested modules they export. A `.resi` narrows both the ReScript surface and the emitted JavaScript, so `dist/` stays clean too.

Everything else in `src/` is an internal `Runtime*` module. Public modules use them but never re-export them — no `module DOM = RuntimeDom` style aliases, because an alias inside a public module republishes the internal.

Three things are worth knowing:

- **`rescript.json`'s `sources.public` field has no effect in ReScript 12.** It is kept because it documents intent (and would start enforcing if upstream fixes it), but it is not the boundary. As a consequence the `Runtime*` modules stay reachable as `Xote.RuntimeDom`, `Xote.RuntimeOwner`, and so on. They are internal regardless, and the `Runtime` prefix is the signal.
- **`XoteJSX` has no `.resi`.** `Elements.props` carries around a hundred type parameters; restating it in an interface would cost far more than it buys. Its prop-conversion helpers are therefore still reachable.
- **`Obj.magic` defeats all of this**, as it defeats any ReScript abstraction. The boundary is a contract against accident, not against determination.

Two guardrails check the boundary instead of asserting it in prose:

| Command | What it checks |
|---|---|
| `npm run test:boundary` | Compiles `tests/consumer` against a staged copy of the publishable package. `allowed/` must compile, `deprecated/` must compile *with a warning*, every file in `forbidden/` must fail. `forbidden/` samples one probe per sealing mechanism rather than listing every internal. |
| `npm run test:exports` | Snapshots the `export { ... }` list of each public `src/*.res.mjs` against `tests/__snapshots__/public-exports.json`. |

Both run as part of `npm test` and in CI. Widening a `.resi` is an API change: expect `test:exports` to fail, and update the snapshot deliberately with `UPDATE_SNAPSHOTS=1 node tests/PublicExports_test.mjs`.

**Removing something reachable needs a deprecation cycle.** Mark it `@deprecated("... Removed in the next major release.")` in the `.resi`, add a probe under `tests/consumer/deprecated/`, and delete it in the next major. Values that were only ever reachable by accident — never named in `AGENTS.md`, `docs/`, or the docs site — can be sealed outright.

**Reactive Primitives (re-exported from rescript-signals):**
- **`Xote.Signal`**: Reactive state cells with `make`, `get`, `peek`, `set`, `update`, plus `batch` and `untrack` from the scheduler. `Signal.make` accepts optional `~name` (for debugging) and `~equals` (a custom `('a, 'a) => bool` comparator) parameters. The default equality is JavaScript `===` (reference/strict), not structural — pass `~equals` when you need deep comparison. `set` only notifies dependents when the new value differs from the current one, preventing unnecessary updates and accidental infinite loops.
- **`Xote.Computed`**: Derived signals that automatically recompute when dependencies change. `Computed.make` accepts optional `~name` (for debugging) and `~equals` (a custom `('a, 'a) => bool` comparator) parameters. Unlike `Signal.set`, a recompute has **no default equality cutoff**: without `~equals`, every recompute notifies downstream observers even when it produced an identical (`===`) value — pass `~equals` (`(a, b) => a === b` for the reference-equality cutoff, or a structural comparator) when downstream observers should ignore equal recomputations. **Lazy with push-based dirty flagging** — when upstream dependencies change, computeds are marked dirty immediately, but only recompute when read (via `Signal.get` or `Signal.peek`). **A failure is a result** (rescript-signals 3.3): a computed whose function throws holds what it threw, and every read throws it again until a dependency changes and a run succeeds; `Computed.make` itself never throws, and a reader is subscribed before the failure reaches it, so a leaf that read a failed computed runs again when it recovers. **Lifetime follows subscribers, not owners**: Xote never registers a computed you create with the rendering region, but `rescript-signals` detaches a computed from its sources whenever it has no subscribers — it starts detached, attaches when its first subscriber (an effect, a reactive leaf, another attached computed) links to it, and detaches again when the last one unlinks, keeping its dependency list so a later read can re-attach it. A computed read only by a component's own leaves and effects therefore goes cold when that component's region is disposed; one that something outside the region still subscribes to stays attached and keeps updating. `Computed.dispose(signal)` forces a detach, but the computed stays readable and the next subscriber re-attaches it.
- **`Xote.Effect`**: Side effects that run when dependencies change. **Can return cleanup callbacks** — signature is `unit => option<unit => unit>`. Two entry points: `Effect.run` is fire-and-forget and returns `unit`; `Effect.runWithDisposer` returns a `disposer` with a `dispose()` method for manual teardown. Both accept an optional `~name` for debugging. An effect created while a component is rendering belongs to that component and is disposed when it unmounts; one created outside a render lives until its disposer is called. Every run of an effect happens under the context it was created under (see `Xote.Context`), which is how a later pass of a reactive block renders with the context its first pass had; a run that throws under a `View.ErrorBoundary` is handed to that boundary instead of propagating. A run that ends in `Signals.Async.NotReady` (it read an async value with none yet — see "Async values" below) is not a failure: the scheduler keeps the effect waiting and runs it again once the value arrives, and an effect created under a `View.Suspense` makes that suspense wait meanwhile — `Effect.runWithDisposer` opens a `RuntimeLifecycle.suspendOn` wait plus a `flightOn` share of its `inFlight` count on the first run that ends in `NotReady`, and ends both on the next run that does not (whether it succeeds or fails for real) and on disposal. Disposal is final and exact: a disposed effect never runs its body again even if the scheduler had already queued it, and each run's cleanup fires at most once — before the next run, or on disposal, never both.

- **`Xote.Async`** (**experimental**: its API may change in a minor release; `Resource` is the stable way to load data): Async values (rescript-signals 3.3's `Async`): `Async.make(fetch)` is a computed over a promise — what `fetch` reads before its first `await` is its dependencies, only the latest fetch settles, and later fetches keep the previous value readable. Until the first value a read throws `Async.NotReady`; a computed holds it, a reactive leaf or block waits for the value (see `Xote.Effect`), `Async.isPending(fn)` tells whether `fn` read anything still loading, and `Async.mutate(value, next)` sets the value by hand and drops the fetch in flight. The shim's two additions: during a server render `make` returns a computed that is never ready and starts no fetch, as `Resource.make` does; and the fetch reads a private `attempt` counter and records each failure it ends in (a side `.catch` on the promise, or a synchronous throw) in `RuntimeRetry` with the way to bump that counter, so an error boundary's retry can fetch the value again. An eager read in a **component body** of a value not ready is an error (`RuntimeContext.renderComponent` turns `NotReady` from a body into a descriptive `JsError`): a body runs once and untracked, so it would never see the value arrive. Renderers that read a leaf once before its effect takes over — `RuntimeRender` and `RuntimeTemplate` text leaves, a keyed list's initial items, `Hydration`, `SSR` text, fragments, lists and attributes — go through `RuntimeNode.peekOr`/`peekText`/`peekAttr`, which treat `NotReady` as "nothing yet" (empty text, no items, no attribute); the effect fills it in. Hydration makes a text node when the server rendered an empty one (the browser creates none for empty text between the markers).

These four are explicit re-export shims (`src/Signal.res`, `src/Computed.res`, `src/Effect.res`, `src/Async.res`) over `rescript-signals` — deliberately not `include`, so a new helper upstream does not silently become Xote public API. `Signal.t<'a>` is **abstract**: it is the upstream signal record at runtime, but the type system hides the fields, so `signal.value = x` cannot bypass the scheduler.

**Xote Modules:**
- **`Xote.View`**: Core rendering primitives. Defines the virtual node types (`Element`, `Text`, `SignalText`, `Fragment`, `SignalFragment`, `Keyed`, `LazyComponent`, `KeyedList`) and exposes node constructors (`text`, `signalText`, `signalInt`, `signalFloat`, `int`, `float`, `bool`, `fragment`, `signalFragment`, `tracked`, `each`, `eachWithKey`, `element`, and `render` — a `MaybeSignal.t`-to-`node` combinator that renders a `Static` value once and a `Reactive` one through a `SignalFragment`, flattening a `Fragment` result into the pass so keyed children stay reconcilable), the JSX rendering components (`For`, `Show`, `Maybe`, `Value`, `ErrorBoundary`, `Suspense`, `Portal`, `Text`, `Int`, `Float`, `Bool`), attribute helpers (`attr`, `signalAttr`, `computedAttr`, `optionalAttr`, `optionalSignalAttr`, `optionalComputedAttr`, `Attr`), element refs (`Ref.make`, `Ref.fromCallback`, `Ref.get`, `Ref.peek`, taken by an `Element`'s optional `ref` field, `View.element`'s `~ref` and the JSX `ref` prop), the lifecycle hooks `onMount` and `onCleanup`, the `null`/`empty` placeholders, and `mount`/`mountById`. It also exposes the two helpers `@xote.component` emits: `child` (runtime coercion of a bare JSX child) and `probe` (hidden-read detection — see the PPX section below). Note that `child` is typed `'a => node`, so it **erases type checking in child position**: under the annotation a record or variant in `{…}` compiles and renders `"[object Object]"` with a development-only console warning (gated on the same `__XOTE_DEV__` / `NODE_ENV` flag as `probe`), where unannotated code would have failed to compile. That is the deliberate price of the zero-ceremony bare child. The renderer itself lives in the internal `RuntimeRender` module, the node types in `RuntimeNode`, the owner-based cleanup system in `RuntimeOwner`, and the template cloning that renders repeated shapes in `RuntimeTemplate`.
- **`Xote.Html`**: Convenience constructors for common HTML tags (`div`, `span`, `button`, `input`, `h1`-`h3`, `p`, `ul`, `li`, `a`). Thin wrappers over `View.element`. For tags not listed, call `View.element(tag, ...)` directly or use JSX.
- **`Xote.XoteJSX`**: Generic JSX v4 implementation that enables JSX syntax for creating Xote components. Provides `jsx`, `jsxs`, `jsxKeyed`, `jsxsKeyed` functions and an `Elements` module for lowercase HTML tags with a broad set of supported attributes (standard, form/input, link, media, accessibility, drag-and-drop, and data attributes) plus an `attrs` escape hatch for anything else. Named `XoteJSX` (not `JSX`) to avoid colliding with unrelated modules when consumers use `open Xote`. Note: to defer side-effecting component evaluation out of any surrounding `Computed` context, `XoteJSX.jsx` wraps user-defined components in `View.LazyComponent`.
- **`Xote.MaybeSignal`**: Static-or-reactive value wrapper exposing the type `t<'a> = Reactive(Signal.t<'a>) | Static('a)` plus `static`, `reactive`, `computed` (derives a `Reactive` from a `unit => 'a`), `fold` (the single total branch over the two cases), `get` (tracked read), `peek` (untracked read), `isStatic`/`isReactive`, `map`, `toSignal`, and `ofUnknown`. Use it anywhere an API should accept either a plain value or a signal — JSX props are the most common case, not the only one. Notes on the trickier members:
  - `fold` takes `~static` and `~reactive` callbacks — the two are exactly the inverses of the `static` and `reactive` constructors, so `~reactive` receives the `Signal.t`, not its value. `get` and `peek` are built on it, and `View.render` is the same branch at the node level. It reads well in a pipe; `switch` on the constructors is equally fine and gives you exhaustiveness checking, so use whichever is clearer at the call site.
  - `map` and `computed` run their function once immediately. For a `Reactive` value the result is backed by a `Computed` that is **not** marked library-owned (that marking is reserved for computeds the library allocates to back a node), so like any computed you create it is attached to the source only while something subscribes to it, and detaches when the last subscriber goes. Hold on to long-lived mapped values rather than rebuilding them per update: each rebuild allocates a new computed and runs the function again.
  - `toSignal` returns `Some(source signal)` for `Reactive` and `None` for `Static` — a plain value has no underlying signal, and the old behavior (lifting `Static` into a fresh, detached, writable signal) was a footgun. To lift a `Static` value into a signal explicitly, write `MaybeSignal.fold(value, ~static=v => Signal.make(v), ~reactive=s => s)` — `~static=Signal.make` does not typecheck, because `Signal.make` carries optional `~name`/`~equals` arguments.
  - `ofUnknown` normalizes an untyped value (raw / `Signal.t` / `unit => 'a` thunk / already-wrapped `t`) into a `t`. It is the single coercion behind every JSX surface that accepts untyped props, in both the ReScript and the hand-written JS runtime. It is unchecked by design — use `static`/`reactive`/`computed` in typed code.
  - The JS export for `static` is `$$static` (ReScript escapes the reserved word), which matters for consumers importing `xote/maybe-signal` from JavaScript.
- **`Xote.Prop`**: **Deprecated** alias of `Xote.MaybeSignal`, kept for backwards compatibility. `Prop.t` is a type alias of `MaybeSignal.t` (same constructors, same runtime representation), so values are interchangeable and migrating is a rename: `Prop.static` → `MaybeSignal.static`, `Prop.signal` and `Prop.reactive` → `MaybeSignal.reactive`, `Prop.get` → `MaybeSignal.get`. The deprecations live in `src/Prop.resi`: ReScript only reports warning 3 for values declared in an interface file, so `@deprecated` on the implementation's `let` bindings alone is silently ignored at call sites. `XoteJSX.Prop` and `Router.Link.Prop` re-export this module (not `MaybeSignal`), so those paths warn too.
- **`Xote.Resource`**: Asynchronous values as signals. `Resource.make(fetch)` returns a `Resource.t<'a>`, which *is* a `Signal.t<Resource.state<'a>>` (`Pending | Ready('a) | Refreshing('a) | Failed(exn)`), so it is read with `Signal.get` and the PPX detects the read. A resource is a view of an async value (`Signals.Async`, rescript-signals 3.3): `makeAsync` makes the async value, whose fetch reads a `trigger` signal (bumped by `refetch`) and calls the user's fetch, so signals read before its first `await` are dependencies and a change fetches again; only the latest fetch settles. The resource signal itself is a `Computed` (`view`) reading the async value — a value as `Ready`, or `Refreshing` while `Async.isPending` (the previous value kept), `NotReady` as `Pending`, a failure as `Failed`. One effect per resource reads that view: it keeps the async value attached, so a dependency change fetches again at once even with nothing else reading the resource (an async value alone is lazy), and it ends the creator's suspense wait when the state first leaves `Pending` and starts or finishes its `inFlight` share as the state is or is not loading. `mutate` is `Async.mutate` (drops the fetch in flight, settles the value). `refetch` and `mutate` reach the async value through a `WeakMap` keyed by the resource signal. During a server render (`RuntimeLifecycle.serverRendering`) no async value is made and no fetch starts; the resource is a plain `Pending` signal. A resource created under a `View.Suspense` holds it until its first fetch settles (or until the creating component is released); later fetches never suspend again. `Resource.hold(resource)`, called in a component body, makes that component's nearest suspense wait for a resource created elsewhere under the same rule (until it first leaves `Pending`), released with the component. Every fetch, first or later, of a resource counting toward a suspense (created or held below it) also counts toward that suspense's `inFlight`, which `View.Suspense.pending()` reads. Resources derive from one another without a fetch of their own: `map`/`map2`/`map3`/`all` are `Computed`s over source states (`Failed` first, then `Pending`, then the derived value, `Refreshing` while a source refreshes), re-running the function only when a source *value* changes and cut off by `sameState` (same case, same payload by `===`); they suspend nothing by being created. `chain(source, fetch)` is an internal resource built by `makeAsync(~suspends=false, ...)` whose fetch reads the source's value through a `Computed` with a `===` cutoff — while the source has no value that read throws `NotReady` or its failure, so the async value holds that instead of fetching; a source that only starts or stops refreshing is stopped by that cutoff and fetches nothing (rescript-signals 3.3 does not recompute what sits behind an unchanged `~equals` computed); it is wrapped in a computed that shows the source's `Pending`/`Failed`/refreshing, and `hold`s that computed so it suspends its creator's boundary. A `links` `WeakMap` sends `refetch`/`mutate` on a derived resource to its sources (refetch, batched and de-duplicated; mutate is a no-op) and on a chain to its own resource.
- **`Xote.Context`**: Values a component makes available to everything it renders. `Context.make(default)` declares one; `<Context.Provider context value>` (or `Context.provider(context, value, children)`, or `Context.provide(context, value)` in a component body) provides a value; `Context.use(context)` reads the nearest one, or the default. A provision is scoped to the providing component — siblings and parents never see it, and each instance of a providing component scopes its own value. `provide` raises outside a component body. `use` is meant for component bodies; effects and the reactive blocks a body renders see the same value on later runs, while event handlers and timers run outside any render and get the default. Providing a value does not make it reactive: provide a `Signal.t` for that. Mechanics live in the internal `RuntimeContext` module (see "Context scoping" below).
- **`Xote.Router`**: Signal-based client-side router with pattern matching, dynamic routes, base path support, scroll position restoration, and a global singleton state (via `Symbol.for()`) that works across multiple bundles.
- **`Xote.Route`**: Route matching. `Route.match(pattern, pathname)` returns `Match(params)` or `NoMatch`. `parsePattern`, `matchPath`, `compile`, `matchCompiled` and `matchPathname` are `@deprecated` and go away in the next major.
- **`Xote.SSR`**: Server-side rendering to HTML strings with hydration markers (`<!--$-->`, `<!--#-->`, `<!--kl-->`, `<!--k:KEY-->`, `<!--lc-->`).
- **`Xote.SSRContext`**: Runtime environment detection (`isServer`, `isClient`) and helpers (`onServer`, `onClient`, `match`).
- **`Xote.SSRState`**: State serialization/restoration between server and client. Includes a `Codec` system for type-safe encoding/decoding and a `sync`/`signal` API for seamless server-client state transfer.
- **`Xote.Hydration`**: Client-side hydration that walks server-rendered DOM, attaches reactive effects, event listeners, and sets up keyed list reconciliation without re-rendering.
- **`Xote.Devtools`**: The devtools data model (`xote/devtools` entry). `install` merges the reactive graph from `rescript-signals` (`Signals.Debug`, found at runtime through `Symbol.for("rescript-signals.debug")`, so every loaded copy is instrumented) with the renderer's events from `RuntimeDevtools`. Ids follow creation order, so a deterministic program gets the same ids every run. Reads: `snapshot`, `inspect`, `scopes`, `writersOf`, `targetOf`, `history`. Analysis: `record` + `Budget.check`, `why`, `leaks`. `mute(fn)` hides what `fn` creates. Install before creating anything reactive.
- **`Xote.DevtoolsPanel`**: An in-page panel built with Xote over `Devtools`. `mount(~target=?, ~expanded=?, ())` returns the unmount function; Ctrl+Shift+X toggles it. Tabs: Graph (layered SVG from signals to DOM bindings, with filters, zoom and a detail pane showing `why`), Timeline (events grouped by update), Scopes and Issues. It renders in a shadow root, builds everything under `Devtools.mute`, and applies the app's events once per animation frame.

**Internal modules** (prefixed `Runtime`, no compatibility guarantee): `RuntimeNode` (the `node`/`attrValue` types and `resolveAttr`/`peekAttr`), `RuntimeRender` (DOM rendering and keyed reconciliation), `RuntimeTemplate` (skeleton cloning for repeated node shapes), `RuntimeContext` (context frames and component evaluation), `RuntimeDom`, `RuntimeOwner`, `RuntimeHtml`, `RuntimeAttr`, `RuntimeValue`, `RuntimeJsxProp`, `RuntimeHydrationMarkers`, `RuntimeDevtools` (the renderer's devtools hook: one `enabled` flag guards every instrumentation point; events carry raw owners/regions/DOM nodes, which `Devtools` maps to ids).

### Reactivity Model

All reactive behavior is provided by **rescript-signals**:

**Dependency Tracking**: When an observer (effect or computed) runs, any `Signal.get` calls during execution register the signal as a dependency. Dependencies are re-tracked on every observer run.

**Scheduling**: When `Signal.set` is called, all dependent observers are scheduled and run **synchronously**. The scheduler uses level-based ordering (each observer's level is derived from its computed dependency chain) so computeds flush before effects and downstream observers never see inconsistent intermediate state.

**Lazy Computeds with Push-based Dirty Flagging**: When dependencies change, computeds are marked dirty immediately (the dirty flag is pushed through the graph), but actual recomputation is deferred until the computed is read via `Signal.get` or `Signal.peek` (which calls `ensureComputedFresh`). A computed with no active readers will stay dirty and never recompute.

**Equality**: By default `Signal.set` uses JavaScript strict equality (`===`) to decide whether to notify subscribers, so reassigning a primitive to the same value is a no-op but a new object/array reference will always propagate. Pass `~equals=(a, b) => ...` to `Signal.make` for deep/structural comparison when you want identity-invariant updates.

**Batching**: `Signal.batch(fn)` defers scheduler flushing until `fn` returns, so a burst of `Signal.set` calls triggers each effect at most once. Batches can be nested and return a value. `Signal.untrack(fn)` disables dependency capture inside `fn`, which is the idiomatic way to read a signal without subscribing the current observer to it (there is also `Signal.peek(signal)` for a single untracked read).

**Owner System**: Reactive state is owned per *region* (the internal `RuntimeOwner` module): a keyed row, one pass of a `SignalFragment`, a hydrated row. Each region has one owner — a single array of disposers and library-owned computeds — and the reconciler disposes it when it removes the region, so nothing hangs off DOM nodes and disposal never walks the DOM. Three things register with the region that is rendering: the effects the renderer creates for reactive text and attributes, the computeds the library allocates to back a node (`View.child`, `tracked`, `each`, `Show`/`Maybe`/`Value`, `signalText`), and any `Effect.run` a component body sets up. A signal or computed the consumer built is never disposed on their behalf.

**Context scoping**: the values provided above a component form a *frame*, an immutable list held in `RuntimeContext.current`. Every renderer evaluates a `LazyComponent` through `RuntimeContext.renderComponent(fn, render)` — `RuntimeRender`, the three `RuntimeTemplate` paths (`render`, `record`, `fillNode`), `Hydration` and `SSR` — which runs the body untracked, renders the result under whatever the body provided, and puts the frame back afterwards (also when the render throws). `Effect.runWithDisposer` passes its body (and the cleanup it returns) through `RuntimeContext.bind`, which captures the current frame and re-installs it on every run, outside any component body. That includes the null frame: a write made while a component renders flushes effects on the same stack, and an effect created under no frame must not run under the one installed there. When nothing is installed — the usual flush — such an effect runs its body directly, so an app without providers pays one closure call per run. Because `driveSignalFragment` and `attachKeyedList` drive their passes from effects, later passes and rows built on later updates see the context of the first pass. A new place that evaluates a `LazyComponent`, or that runs render work outside an effect, must go through these two helpers.

**Refs and lifecycle**: rendering builds DOM detached and inserts it at the end, so anything that needs the DOM in place waits in the internal `RuntimeLifecycle` module. Every operation that renders and inserts — `View.mount`, `Hydration.hydrate`, each `driveSignalFragment` pass and each `attachKeyedList` reconcile — runs through `RuntimeLifecycle.rendering`, and what was scheduled during it flushes when the outermost one returns: element refs first (`attachRef`, called by every renderer that creates or adopts an element — `RuntimeRender`, `RuntimeTemplate`'s `record` and `fillElement`, `Hydration`), then `onMount` callbacks, in registration order (parents before children). Each entry is owned by the region rendering when it was scheduled and is dropped if that region is released first, so a subtree an error boundary replaced never mounts. An entry scheduled outside any render operation (a component function called eagerly, as in `View.mount(app(), el)`) goes to a separate eager queue that only the next *root* operation — `View.mount` or `Hydration.hydrate`, which pass `~root=true` — or a microtask takes, so an unrelated update finishing first cannot run it before its DOM exists. An operation that throws drops what it scheduled at every depth, not only the outermost, since a boundary further out may swallow the failure. A callback that throws does not stop its batch: both queues drain and the first failure is rethrown after. Nothing is scheduled where there is no `document`. Anything that renders rows (`KeyedList`, `reconcileKeyed`, hydration's keyed rows) registers the row with its region before rendering it, so a row that fails partway is still released; and `RuntimeOwner.disposeOwner` empties the owner it releases, so an owner reached twice — a boundary's subtree, released by the boundary and again by the region above — runs each cleanup once. `onMount` captures the region's owner and the context frame, so `onCleanup` and `Effect.run` inside it belong to the component and a failure goes to its boundary. `SSR` renders under `RuntimeLifecycle.server`, which schedules nothing. A ref is released (set back to `None`) by a disposer on the rendering region, unless it has moved on to another element. In `RuntimeTemplate` a ref is part of an element's structure (`hasRef`): an element with one is active, so each clone hands over its own element. The PPX leaves a `ref` prop exactly as written, like `attrs` and `data`.

**Suspense** rides on the same frame and the same queue. `View.Suspense` makes a `RuntimeContext.suspense` (a `pending` count, its enclosing suspense, and held refs and mounts) and installs it in the frame of its children, which render straight away inside a wrapper `div` whose style is `display: none` while `pending > 0`; the fallback is a `Show` over the same condition, and the whole thing is one `SignalFragment`, so hydration re-renders it. `RuntimeLifecycle.suspend` (called by `Resource.make`) bumps the nearest suspense's count and returns the idempotent call that ends the wait; `suspendOn` does the same for a given suspense (what `Resource.hold` uses, having captured it in the body). A second counter, `inFlight`, counts resources with a fetch in flight and holds nothing back: each resource gets one idempotent `start`/`finish` share of it (`RuntimeLifecycle.flight`/`flightOn`), started when a fetch begins and finished when the latest fetch settles, on `mutate` and on release, so a fetch replacing another leaves it unchanged. Effects are the third source of both counts: an effect created under a suspense whose run ends in `Async.NotReady` holds a wait and an `inFlight` share until a later run gets past it or it is disposed (see `Xote.Effect`), which is how a leaf, a `tracked` block or a list reading an async value keeps the fallback up. `View.Suspense.pending()` reads the frame's suspense in a component body and returns a library-owned computed `inFlight > 0` (with an equality cutoff), or a constant `false` signal outside any suspense; called outside a body (`RuntimeContext.inBody` false) it warns in development, since the frame installed there is not the caller's. Every lifecycle entry records the suspense it was scheduled under; at flush, `RuntimeContext.waitingSuspense` finds the innermost one still waiting and the entry is held there instead of running. Held entries are the queue's own entries (`RuntimeContext.scheduled`), not closures over them. When a suspense's count reaches zero, `releaseHeld` puts them back in the queue on a microtask — after the update that ended the wait has finished, so the wrapper is visible and a region the update released has already marked its entries dead — and the flush checks each again, holding it in its own suspense chain if that waits once more. On the server `Suspense` renders only its fallback and never evaluates its children.

**Portals**: `View.Portal` renders nothing where it stands (an empty fragment, which SSR and hydration both skip). Its body renders the children detached, between two anchor comments in a document fragment, as part of the render in progress — so under the portal's region, context frame and error boundary, and a failure in them is a failure of the portal's render. `RuntimeLifecycle.insertion` schedules the move into `target` (or `document.body`) as an entry of the ref queue, ahead of every ref and `onMount` the children scheduled, so a component's `onMount` sees the refs inside its portal; an entry dropped with its region means the content is never inserted. A cleanup registered before anything renders removes the anchor range (`RuntimeDom.removeRange`), which takes whatever the children inserted into it after mounting — keyed rows, replaced passes — too. With no document, or during a server render, the body renders nothing.

**Async values** in the renderer: `NotReady` (from `Xote.Async` or any `Signals.Async` value) means "not yet", never a failure, wherever it is read: a reactive leaf or block waits (see `Xote.Effect` above), error boundaries let it pass, and an eager read in a **component body** is turned into a descriptive `JsError` by `RuntimeContext.renderComponent`. `View.child` takes its general tracked-fragment path when its shape probe hits `NotReady`, so a bare `@xote.component` child waits too. One-shot reads go through `RuntimeNode.peekOr`/`peekText`/`peekAttr` (see `Xote.Async`). `Resource` is built on the same `Signals.Async`, so both share one engine; the tests in `tests/Async_test.res` cover `Xote.Async` and the renderer.

**Error boundaries** ride on the same frame. A failure that reaches code with no boundary above it is *escaped* (`RuntimeContext.escape` marks the thrown value in a `WeakSet`) and propagates; a boundary it passes through on the way out — the write that flushed it was made inside that boundary's subtree — rethrows it instead of claiming it. `Signals.Async.NotReady` is never a failure: `within` rethrows it to the scheduler instead of calling `fail`, and `renderBoundary` lets it pass rather than rendering its fallback. Since rescript-signals 3.3 a computed holds its failure, so one created with `~equals`, which recomputes in the scheduler's own flush, no longer throws there: its failure reaches the leaf that reads it, and that leaf's boundary. One thing still bypasses boundaries: rescript-signals keeps an effect queued when a flush throws, so a failure that escapes every boundary re-runs on the next write anywhere. `View.ErrorBoundary` renders as a `SignalFragment` over a failure signal whose healthy branch is a `LazyComponent` that calls `RuntimeContext.installBoundary` and returns the children, so every frame below it carries the boundary. Failures reach it two ways. A synchronous one — a body throwing, or an effect's first run throwing while the subtree renders (`bind` records it in the boundary's `caught` rather than letting it escape `Effect.run`) — is handled by `renderBoundary`, which renders the subtree under an owner of its own, disposes that owner on failure, and renders the fallback in place under the frame *outside* the boundary. A failure on a later run (`bind` sees the boundary is not rendering) calls `report`, which sets the failure signal so the boundary's own pass swaps the subtree for the fallback. With no boundary in the frame, `bind` rethrows, so failures propagate exactly as before. SSR renders the fallback into the HTML; hydration re-renders the boundary's region like any `SignalFragment`. The boundary remembers the failure its fallback shows; `reset` first calls `RuntimeRetry.retry` with it, which bumps the `attempt` counter of every async value that recorded that failure (keyed by identity in a `WeakMap`, unwrapping ReScript's `JsExn`, so a computed rethrowing the same value matches; non-object failures cannot be keys and are only re-rendered), then clears the failure and re-renders the children in the same batch — so a failed async value created outside the boundary fetches again instead of rethrowing its held failure.

**Component bodies are their own scope**: rendering happens inside the enclosing region's effect — every `SignalFragment` (a `tracked` block, `Show`, `For`, a ppx-emitted tracked branch) renders its children from one — so a component function is invoked untracked. An eager read in a body is the one-shot read it reads as, and does not subscribe the region that is rendering it; without that, one unrelated update would rebuild the whole region wholesale and take input focus and scroll position with it. Reads deferred into a thunk, a `Computed` or an `Effect` open their own scope and are unaffected, so a `tracked` block still subscribes to everything its own body reads.

### ReScript Configuration

- **Build system**: ReScript compiler v12+ with `esmodule` output format
- **Output**: In-source compilation (`.res.mjs` files alongside `.res` files)
- **Namespacing**: `namespace: true` in `rescript.json` automatically scopes every module under `Xote`. The public API is defined by the `.resi` interface files in `src/` — see [Public API Boundary](#public-api-boundary).
- **Dependencies**: `rescript-signals` ^3.3.0 (the only runtime dependency). 3.3 is the release that holds computed failures and adds `Async`, which Xote re-exports as `Xote.Async` and builds `Resource` on.
- **JSX**: ReScript JSX v4 configured with `module: "XoteJSX"` (generic JSX transform). Consumers must mirror this in their own `rescript.json`.

### Component System

Components are functions returning `node` types. The virtual node types are:
- `Text(string)` - Static text
- `SignalText(Signal.t<string>)` - Reactive text
- `Element({tag, attrs, events, children})` - HTML elements
- `Fragment(array<node>)` - Static grouping
- `SignalFragment(Signal.t<array<node>>)` - Reactive grouping (replaces children on change)
- `LazyComponent(unit => node)` - Deferred evaluation
- `KeyedList({signal, keyFn, renderItem})` - Efficient list reconciliation with key-based identity

Xote supports **two syntax styles**:

#### Function-based API (Component module)
1. **Static text nodes**: `text("hello")`
2. **Reactive text nodes**: `signalText(() => ...)` - accepts a function that computes the text value
3. **Type-specific helpers**: `signalText`, `signalInt`, `signalFloat` for reactive values; `int`, `float` for static values
4. **Unified attributes**: `attrs` parameter accepts static, signal, or computed values via helper functions:
   - `attr("key", "value")` - static string attribute
   - `signalAttr("key", signal)` - reactive attribute from a signal
   - `computedAttr("key", () => ...)` - reactive attribute from a computed function
   - `optionalAttr("key", option)`, `optionalSignalAttr("key", signal)`, `optionalComputedAttr("key", () => ...)` - the same three over `option<string>`, where `None` **removes** the attribute (see "Attribute & Property Handling")
5. **Lists**:
   - `each(signal, renderItem)` - simple reactive list (re-renders all items on change)
   - `eachWithKey(signal, keyFn, renderItem)` - efficient keyed list with DOM reconciliation (preserves element identity, only updates changed items)
6. **Event handlers**: `events` parameter for DOM event listeners
7. **Null node**: `View.null()` - renders an empty text node
8. **HTML element helpers**: `Html.div`, `Html.button`, `Html.p`, etc. live in the `Xote.Html` module — use them when writing the function-based API. For tags not covered, fall back to `View.element("tag", ...)`.
9. **Mounting**: `mount(node, container)` or `mountById(node, "element-id")` to attach to DOM

#### The `@xote.component` PPX (recommended; semantics not yet frozen)

`@xote.component` (implemented by the native PPX in `ppx/ppx.ml`, enabled by consumers via `"ppx-flags": ["xote/ppx/ppx"]`) is the recommended way to write components. Its semantics are **not frozen** — the per-file opt-in, `View.child`'s untyped child position, and never-thunking user-component props are all still open (see "Not settled yet" in `ppx/README.md`). It derives the props record exactly like `@jsx.component` (which it emits under the hood, so its one-component-per-module rule applies) **and** decomposes the returned JSX into fine-grained reactive leaves:

- an attribute or `<View.Text/Int/Float/Bool>` child that *eagerly* reads a signal is thunked, so only that leaf re-runs;
- a **bare `{…}` child** (scalar, signal read, array, node) is wrapped in `View.child`, which coerces it at runtime — no value-primitive ceremony;
- an `if`/`switch` in child position is wrapped in `View.tracked`, tracking only the condition/scrutinee (including reads in `when` guards); leaves inside branches stay fine-grained;
- values that are already reactive (a `() => …` thunk, a `Computed`, `Prop.reactive(…)`) are left alone — the annotation is a safe drop-in;
- **user-component props are never thunked**: `<Card label={Signal.get(x)} />` is a deliberate one-shot read; pass the signal itself for a reactive prop. Children and JSX-valued props of user components are still decomposed.

Detection covers `Signal.get` **and** `MaybeSignal.get`/`Prop.get`, counts an `Async.isPending(fn)` call as a read (it runs `fn` at once, tracked), and follows aliases (`let g = Signal.get`, `module S = Signal`, `open Signal`), local reactive helpers, and helpers in a module declared in the same file. It is still syntactic, so reads hidden behind an **imported** helper, or hoisted into a plain `let` binding (`let label = Signal.get(count)->Int.toString`), compile to static one-shot values; the escape hatch is to wrap the value in `() => …` yourself.

Those remaining cases are no longer silent. A value leaf whose expression contains a call the PPX cannot resolve is emitted wrapped in `View.probe`: on its **first** evaluation it runs inside a throwaway computed and, if that computed subscribed to anything, a warning naming the source location is logged (and the value is read back through the computed, so an enclosing `tracked` block's dependencies are unchanged). No dependencies means no warning and no behaviour change, so there are no false positives. Each site is probed once — later evaluations are a plain call — and probing is skipped entirely when `globalThis.__XOTE_DEV__` or `process.env.NODE_ENV` says production. Full rules and limitations: `ppx/README.md`. The npm package ships the PPX as prebuilt per-platform binaries selected by `ppx/postinstall.js`; Xote's own `src/` never uses the annotation.

#### JSX Syntax
Xote supports ReScript's generic JSX v4 for a declarative component syntax:

```rescript
let app = () => {
  <div class="container">
    <h1> {View.text("Hello JSX")} </h1>
    <button onClick={handleClick}>
      {View.text("Click me")}
    </button>
  </div>
}
```

**JSX features**:
- Lowercase tags (`<div>`, `<button>`, etc.) create HTML elements via the `XoteJSX.Elements` module
- Supported HTML attributes include:
  - Standard: `id`, `class`, `style`, `title`
  - Form/input: `type_`, `name`, `value`, `placeholder`, `disabled`, `checked`, `required`, `readOnly`, `maxLength`, `minLength`, `min`, `max`, `step`, `pattern`, `autoComplete`, `multiple`, `accept`, `rows`, `cols`, `autofocus`, `action`, `method`
  - Label: `for_`
  - Link/media: `href`, `target`, `src`, `alt`, `width`, `height`
  - Global: `draggable`, `hidden`, `contentEditable`, `spellcheck`
  - Accessibility: `role`, `tabIndex`, `ariaLabel`, `ariaHidden`, `ariaExpanded`, `ariaSelected`
  - Data: `data` (an `Obj.t`/`Dict.t` expanded into `data-*` attributes)
  - Escape hatch: `attrs` (see below) for anything without a typed prop
  - SVG root: `xmlns`, `xmlnsXlink`, `version`, `viewBox`, `preserveAspectRatio`
  - SVG geometry: `d`, `pathLength`, `cx`, `cy`, `r`, `rx`, `ry`, `x`, `y`, `x1`, `y1`, `x2`, `y2`, `fx`, `fy`, `dx`, `dy`, `points`, `transform`, `transformOrigin`
  - SVG presentation: `fill`, `fillOpacity`, `fillRule`, `stroke`, `strokeWidth`, `strokeLinecap`, `strokeLinejoin`, `strokeDasharray`, `strokeDashoffset`, `strokeOpacity`, `strokeMiterlimit`, `opacity`, `color`, `visibility`, `vectorEffect`, `pointerEvents`
  - SVG clipping/filter: `clipPath`, `clipRule`, `mask`, `filter`
  - SVG text: `textAnchor`, `dominantBaseline`, `fontFamily`, `fontSize`, `fontWeight`, `letterSpacing`, `wordSpacing`, `textDecoration`
  - SVG gradient/stop: `offset`, `stopColor`, `stopOpacity`, `gradientUnits`, `gradientTransform`, `spreadMethod`
  - SVG markers: `markerStart`, `markerMid`, `markerEnd`
  - SVG xlink (legacy): `xlinkHref`
- Props support raw values, `MaybeSignal.t<'a>` (`Static` / `Reactive`), raw `Signal.t<'a>`, or a computed `unit => 'a` function for flexible static/reactive handling. These element props are untyped by design (each is its own type variable, resolved at runtime by `MaybeSignal.ofUnknown`), so `class={42}` compiles and renders `class="42"` — the trade for not requiring a wrapper. Props with a declared type (`View.Show`, `View.For`, `View.Maybe`, `View.Value`, and user components) take a `MaybeSignal.t` and are checked normally
- Event handlers: `onClick`, `onInput`, `onChange`, `onSubmit`, `onFocus`, `onBlur`, `onKeyDown`, `onKeyUp`, `onMouseEnter`, `onMouseLeave`, `onMouseDown`, `onMouseMove`, `onMouseUp`, `onContextMenu`, plus drag-and-drop: `onDrag`, `onDragStart`, `onDragEnd`, `onDragOver`, `onDragEnter`, `onDragLeave`, `onDrop`
- Children are passed via JSX syntax and rendered as nodes
- Boolean attributes (`disabled`, `checked`, `required`, `readOnly`, `multiple`, `autofocus`, `draggable`, `hidden`, `contentEditable`, `spellcheck`) are added/removed based on the value rather than stringified. `ariaHidden`/`ariaExpanded`/`ariaSelected` are not: ARIA is enumerated, so they render `aria-expanded="false"` rather than dropping the attribute
- `attrs` is the escape hatch for attributes the typed props do not cover — `aria-controls`, `aria-labelledby`, `aria-valuenow`, presence-toggled state attributes, and anything else. Entries are `(key, value)` pairs merged **after** the typed props, so an entry overrides a prop with the same key (the prop is dropped, not rendered twice). A value accepts everything a typed attribute prop accepts (raw value, `Signal.t`, `unit => 'a` thunk, `MaybeSignal.t`, `None`) as well as a `View.attrValue` built with `View.attr`/`View.optionalComputedAttr`/… — which is also how one array mixes static and reactive entries, since the array's values share a single type. `Router.Link` takes the same `attrs` prop

### Router

Signal-based client-side router with:
- **Initialization**: `Router.init(~basePath="/optional-base", ())` - must be called at app entry
- **SSR initialization**: `Router.initSSR(~basePath?, ~pathname, ~search?, ~hash?, ())` - sets location without accessing browser APIs
- **Navigation**: `Router.push(pathname)`, `Router.replace(pathname)` with optional `~search` and `~hash`
- **Route matching**: `Router.route(pattern, params => node)` for single routes, `Router.routes(configs)` for first-match routing
- **Base path**: All routes are relative to the configured base path; browser URLs are automatically prefixed/stripped
- **Scroll restoration**: Saves/restores scroll position on back/forward navigation via `history.state`
- **Global singleton**: Uses `Symbol.for("xote.router.state")` on `globalThis` so all Xote bundles share router state
- **Link component**: `Router.link(~to, ~attrs, ~children, ())` for navigation without page reload
- **JSX Link**: `<Router.Link to="/path" class="nav-link">` for declarative navigation in JSX; takes the same `attrs` escape hatch as HTML elements (`attrs=[("aria-current", "page")]`)

### SSR & Hydration

Full server-side rendering with client-side hydration:

**Server-side (`SSR` module)**:
- `SSR.renderToString(component, ~options?)` - render component to HTML string
- `SSR.renderToStringWithRoot(component, ~rootId?, ~options?)` - with hydration root markers (`~rootId` defaults to `"root"`)
- `SSR.generateHydrationScript(~nonce?)` - generate `<script>` tag that sets `window.__XOTE_HYDRATED__`
- `SSR.renderDocument(~head?, ~bodyAttrs?, ~scripts?, ~styles?, ~stateScript?, ~nonce?, component)` - full HTML document
- Uses comment-based hydration markers to identify reactive boundaries
- `renderOptions` type: `{nonce?: string, renderId?: string}`

**State transfer (`SSRState` module)**:
- `SSRState.Codec` - type-safe serialization with built-in codecs for `int`, `float`, `string`, `bool`, `array`, `option`, `tuple2`, `tuple3`, `dict`; and `Codec.make(~encode, ~decode)` for custom codecs
- `SSRState.sync(id, signal, codec)` - register on server, restore on client
- `SSRState.signal(id, initial, codec)` - create and sync a signal in one call
- `SSRState.generateScript(~nonce?)` - generate `<script>` tag with serialized state
- Lower-level API: `SSRState.register(id, signal, codec)` (server), `SSRState.restore(id, signal, codec)` (client), `SSRState.clear()` (reset registry), `SSRState.getClientState()` (read `window.__XOTE_STATE__`)

**Environment detection (`SSRContext` module)**:
- `SSRContext.isServer` / `SSRContext.isClient` - runtime detection
- `SSRContext.onServer(fn)` / `SSRContext.onClient(fn)` - conditional execution
- `SSRContext.match(~server, ~client)` - environment branching

**Client-side (`Hydration` module)**:
- `Hydration.hydrate(component, container, ~options?)` - hydrate server-rendered DOM
- `Hydration.hydrateById(component, containerId, ~options?)` - hydrate by element ID
- `hydrateOptions` type: `{renderId?: string, onHydrated?: unit => unit}`
- Walks existing DOM, attaches effects/events without re-rendering
- Handles all node types including keyed lists and lazy components

### Attribute & Property Handling

The internal `RuntimeDom.setAttrOrProp` helper handles the distinction between HTML attributes and DOM properties:
- `value`, `checked`, `disabled` are set as DOM properties (not attributes)
- Boolean attributes (`checked`, `disabled`, `required`, `readonly`, `multiple`, `draggable`, `hidden`, `contenteditable`, `spellcheck`, `autofocus`) are added or removed based on whether the serialized value is `"true"`. ARIA attributes are deliberately **not** on that list — they are enumerated, so `aria-expanded`, `aria-selected`, and `aria-hidden` render their literal `"true"`/`"false"` value
- A **missing value removes the attribute**: `None` from an optional attribute, or a `null`/`undefined` coming out of an untyped JSX value, calls `removeAttribute` (or resets the property for `value`/`checked`/`disabled`) instead of writing the string `"undefined"`. This is what presence-based styling needs — `data-checked:bg-primary` compiles to `[data-checked]`, so an attribute that is always present, even as `""`, always matches
- All other attributes use `setAttribute`

`View.attrValue` therefore has six variants: `Static`/`SignalValue`/`Compute` over `string`, and `OptionalStatic`/`OptionalSignalValue`/`OptionalCompute` over `option<string>`. Consumers may match on them, but renderers do not — the internal `RuntimeNode.resolveAttr` reduces any of them to `ReadStatic(Nullable.t<string>)` (a value known up front) or `ReadReactive(unit => Nullable.t<string>)` (a read that must run inside an effect), and `RuntimeNode.peekAttr` returns the current value untracked for SSR. `RuntimeRender`, `Hydration` and `SSR` all go through those two, so a new variant only has to be handled once.

## Key Concepts for Development

1. **Unified attributes API**: All attributes use the single `attrs` parameter. Use helper functions `attr()`, `signalAttr()`, or `computedAttr()` to create attribute entries.

2. **Signal equality check**: `Signal.set` uses JavaScript strict equality (`===`) by default and only notifies dependents when the new value differs from the current one. This prevents accidental infinite loops and reduces unnecessary work. Pass `~equals` to `Signal.make` or `Computed.make` when you need a custom comparator (e.g. deep equality for records/arrays) — on a computed, `~equals` controls whether recomputed values propagate to downstream observers, and it is the only cutoff there: a computed **without** `~equals` propagates on every recompute, even one that produced an identical (`===`) value.

3. **Effect cleanup callbacks**: Effects can return `Some(cleanupFn)` to register cleanup that runs before re-execution and on disposal. Return `None` when no cleanup is needed. Signature is `unit => option<unit => unit>`.

4. **Computed lifetime**: `Computed.make` returns a `Signal.t<'a>` directly. Its initial computation records what it read, but it attaches to those sources only once something subscribes to it, and it detaches again when its last subscriber unlinks. Xote does not tie a computed *you* create to the rendering region — no owner disposes it — yet one created in a component body and read only by that component's leaves and effects goes cold when the component unmounts, because disposing the region removes its subscribers. If something outside the region (an effect created outside a render, a long-lived attached computed) still reads it, it stays attached; call `Computed.dispose(signal)` to force a detach. The computeds the library allocates to back a node are additionally marked as its own and disposed with the region, so a block that rebuilds never leaves a leaf computed linked to its sources.

5. **Untracked reads**: Use `Signal.peek(signal)` for a single untracked read, or `Signal.untrack(fn)` to disable dependency capture inside a larger block.

6. **Batching**: Use `Signal.batch(fn)` to coalesce multiple writes so each dependent effect runs at most once per batch. Batches return the value produced by `fn` and can be nested safely.

7. **Module naming**: Source files in `src/` use bare names (`View.res`, `Router.res`, ...). ReScript's `namespace: true` scopes them under `Xote`, so consumers access them as `Xote.View`, `Xote.Router`, etc. There is no `Xote__` prefix and no central `Xote.res` barrel.

8. **Debug names**: `Signal.make`, `Computed.make`, `Effect.run`, and `Effect.runWithDisposer` all accept an optional `~name` argument surfaced for debugging/tooling. Prefer naming long-lived or cross-module reactive primitives when diagnosing graph issues.

9. **Observer re-tracking**: Every time an observer runs, its dependencies are cleared and re-tracked. This ensures the dependency graph stays accurate even when control flow changes.

10. **Exception safety**: The scheduler and observer execution is wrapped in try/catch blocks to ensure tracking state is always restored, even when exceptions are thrown.

11. **ReScript compilation required**: Always compile ReScript before building with Vite. Vite entry points consume the per-module compiled `.res.mjs` files in `src/` (e.g. `src/View.res.mjs`). Hand-written package-entry glue lives in `entries/` so maintained source modules in `src/` stay ReScript-first.

12. **Region-owned cleanup**: Reactive state (effects, computeds) belongs to the region that rendered it — a keyed row, a `SignalFragment` pass, a hydrated row — rather than to individual DOM nodes. A region has one owner, a flat array mixing effect disposers and owned computeds, and the reconciler disposes it when it drops the row or replaces the pass; a nested region (a list inside a row) registers its own release with the region rendering it, so disposal cascades without touching the DOM. The DOM carries no expando and no per-element scope: a static element costs nothing to own, and clearing a ten-thousand-row list runs ten thousand owner disposals instead of a hundred-thousand-node walk. `Effect.run`/`Effect.runWithDisposer` called while a component renders registers with the region rendering that component, so unmounting stops the effect; called outside a render (module level, an event handler) there is no region to belong to and the effect lives until its disposer runs.

13. **Keyed list reconciliation**: `eachWithKey` uses comment-based anchors and a single pass over the new order: a tracked key is kept if its item identity is unchanged and rebuilt in place if not, a new key is built, and stale rows are whatever the row map still holds with an older pass stamp — found without materialising the key set, and not looked for at all when nothing was dropped. Rows are tracked in a `Map` and remember their position after each pass, which is also their relative DOM order, so placement never reads the live children. When the survivors kept their relative order (an append, a removal, a creation from empty) nothing in the document moves and only the fresh rows are inserted, gathered per run into a fragment; otherwise the ordering pass is **minimal**: it leaves in place a longest increasing subsequence of the survivors' previous positions and moves only the rest, so swapping two rows of a thousand costs two `insertBefore` calls rather than one per row. `RuntimeRender.reconcileKeyed` is shared by this pass and the keyed `SignalFragment` path, and the whole list pass is shared by the render path and by hydration, so a hydrated list cannot drift from a rendered one.
14. **Template cloning**: a region renders its repeated shapes by cloning. The first tree of a given root a region sees is rendered node by node; the second is rendered while a static *skeleton* of it is built alongside (elements, static attributes and text, empty placeholders for reactive leaves and dynamic children) together with a *shape* recording what stood at each position; from then on a tree with that root is `cloneNode(true)` of the skeleton, walked against the shape to attach handlers and effects and to write the text and attribute values that differ. The match is soft — a subtree that does not fit its shape is rendered normally and swapped in — so a heterogeneous list still clones what its rows share, and a static value that turns out to vary between rows flips its position to compare-and-set. Text that is an element's only child goes through `textContent`, so no text node is created from script. Up to three skeletons are kept per region (`RuntimeTemplate.maxTemplates`); a region that renders once never builds one. Measured by `benchmarks/dom-ops.mjs`, a thousand rows cost ~2,000 DOM calls instead of ~20,000.

14. **SSR hydration markers**: Comment nodes mark reactive boundaries in server-rendered HTML. The hydration walker uses these to attach reactivity without re-rendering the DOM. A keyed list's own `<!--kl-->` / `<!--/kl-->` markers become its anchors — the end marker is the tail the reconciler inserts before — which is what lets hydration **adopt** the server's rows rather than rebuild them: each row is hydrated through the ordinary path so its handlers and reactive attributes attach to the node the server sent, and it is then reconciled in place. A `SignalFragment` is not adopted this way: its first effect pass clears the container and re-renders.

15. **Router global state**: The router uses `Symbol.for("xote.router.state")` to store state on `globalThis`, ensuring all Xote instances (even from different bundles) share the same router state.

16. **SVG element support**: SVG elements are created with `createElementNS` using the SVG namespace. The component renderer detects SVG tags via `isSvgTag` and uses the appropriate DOM creation method automatically.

17. **JSX component laziness**: `XoteJSX.jsx` wraps user component functions in `View.LazyComponent`, deferring evaluation until render time so effects/computeds created inside a component aren't incorrectly tracked by a surrounding `Computed` context. Render time is inside the enclosing region's *effect*, so the body also runs untracked — see "Component bodies are their own scope" above.

18. **Tracked blocks**: `View.tracked(body)` lowers to `SignalFragment(Computed.make(() => [body()]))`. Every signal read while `body` runs subscribes the block, and dependencies are re-discovered on each run — a read reached only on one branch is unsubscribed when that branch stops being taken. On change the block's children are replaced **wholesale**: no diffing, and local DOM state inside (input focus, scroll) does not survive. Because it lowers to existing node types, SSR emits the standard fragment markers (`<!--#-->` … `<!--/#-->`) and hydration is unchanged. Keep tracked blocks small, use `For`/`eachWithKey` for lists, and prefer `@xote.component` where you want the same inline-read ergonomics without the wholesale rebuild.

## Common Patterns

### Creating reactive state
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

### Batching and untracked reads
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

### Event handlers
```rescript
let increment = (_evt: Dom.event) => Signal.update(count, n => n + 1)
```

### Effects with cleanup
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

### Text nodes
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

### Attributes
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

### Auto-tracked blocks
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

### Lists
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

### JSX Syntax

#### Basic JSX elements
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

#### Attributes without a typed prop (`attrs`)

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

#### Static-or-reactive values with MaybeSignal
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

#### Router with JSX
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

### SSR Example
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

## Reference Documentation

- **Technical deep-dive**: See `docs/TECHNICAL_OVERVIEW.md` for detailed architecture
- **Changelog**: See `docs/CHANGELOG.md` for version history
- **SSR example**: `examples/ssr/` - Full SSR + hydration setup
- **rescript-signals**: https://brnrdog.github.io/rescript-signals - The reactive primitives library
- **TC39 Signals proposal**: https://github.com/tc39/proposal-signals
- **ReScript JSX**: https://rescript-lang.org/docs/manual/latest/jsx

## Known Limitations

1. **SignalFragment updates**: `SignalFragment` replaces all children without diffing (no reconciliation algorithm). Use `eachWithKey` for efficient list updates.
2. **Hydration is one-way**: After hydration, subsequent updates use full client-side rendering (no incremental/streaming hydration).
3. **Synchronous scheduler**: All scheduling is synchronous; there is no microtask/animation-frame integration. Use `Signal.batch` to coalesce updates, but understand that effects still run inline when the batch ends.
4. **Manual JSX key plumbing**: a JSX `~key` (`<li key={id}>`) wraps the element in a `Keyed` node, but that node only takes part in reconciliation when *every* child of a reactive fragment pass is keyed (e.g. the items of `View.each`) — and even there, element identity survives only while the item's props stay shallow-equal between passes, which any child node or freshly-allocated handler closure defeats, so keyed items with children are rebuilt anyway. In a static children array the key has no effect at all. Use `View.eachWithKey` (or `<View.For by=...>`), which keys on *your item* and reconciles by item identity, rather than relying on JSX-level keys.
5. **`each` re-renders fully**: `View.each` recreates every item on change (it is implemented on top of `SignalFragment`). Prefer `View.eachWithKey` when item identity matters.
6. **Templates are learned at runtime, not compiled**: a region clones a skeleton only from its second tree of a given root onwards (see architecture note 14), so the first row of every list and every one-off render still pay node-by-node construction, and a region whose rows share no structure at all — more than three distinct roots — gets no cloning past the third. The shape check walks the tree in JavaScript on every render, which a compiler would do once.
7. **A keyed row must have a single element root**: `eachWithKey`/`<View.For by=…>` remember one node per key, so a row that renders to a `Fragment` — including a component whose root is `<>…</>` — is remembered as the fragment, which appending empties. Such rows render correctly and are removed correctly, but **reordering them does nothing**, because moving an empty fragment moves none of the nodes that came out of it. Give a keyed row a single wrapping element when its order can change.

## Agent Workflow

Guidance for AI coding agents (and humans) making changes to this repository.

### Before Making Changes

1. **Compile first**: Always run `npm run res:build` before testing or building
2. **Understand the module boundary**: The public surface is what the `.resi` files in `src/` declare — see [Public API Boundary](#public-api-boundary). Widening one is an API change; run `npm run test:exports` and `npm run test:boundary` after touching any of them.

### Making Changes

1. Edit `.res` source files in `src/`
2. Run `npm run res:build` to compile
3. Check for compiler errors - ReScript has a strict type system
4. Run `npm run dev` to test in browser if needed

### Key Files

| File | Purpose |
|------|---------|
| `src/View.res` | Public node API: constructors, attributes, JSX components, mount |
| `src/Html.res` | Common HTML element constructors (`div`, `button`, ...) |
| `src/XoteJSX.res` | JSX v4 transform and `Elements` module |
| `src/Router.res` | Client-side routing |
| `src/Route.res` | Route pattern matching utilities |
| `src/SSR.res` | Server-side rendering |
| `src/Hydration.res` | Client-side hydration |
| `src/SSRState.res` | Server-client state transfer |
| `src/SSRContext.res` | Server/client environment detection |
| `src/MaybeSignal.res` | Static/Reactive value wrapper |
| `src/Prop.res`, `src/Prop.resi` | Deprecated alias of `MaybeSignal` (the interface file is what makes the deprecations warn) |
| `src/Signal.res`, `src/Computed.res`, `src/Effect.res` | Explicit re-export shims for `rescript-signals` |
| `src/*.resi` | Interface files - the public API boundary |
| `src/RuntimeNode.res` | Internal `node`/`attrValue` type definitions and attribute resolution |
| `src/RuntimeRender.res` | Internal renderer and keyed reconciler, shared by `View.mount` and `Hydration` |
| `src/RuntimeTemplate.res` | Internal template cloning: skeleton and shape per repeated node shape, soft-matched fill |
| `src/RuntimeOwner.res` | Internal region ownership of effects and owned computeds |
| `src/Resource.res` | Public async resources: a signal of the fetch state, refetched on dependency change; suspends the nearest `View.Suspense` until first load |
| `src/Context.res` | Public context API (`make`, `use`, `provide`, `provider`, `Provider`) |
| `src/RuntimeLifecycle.res` | Internal post-render queue: element refs and `onMount`, flushed when the outermost render operation returns |
| `src/RuntimeContext.res` | Internal context frames and error boundaries: component evaluation (`renderComponent`, `renderBoundary`) and effect binding (`bind`) |
| `src/RuntimeRetry.res` | Internal: which async values a failure came from (`record`), so an error boundary's `reset` can fetch them again (`retry`) |
| `src/Devtools.res`, `src/RuntimeDevtools.res` | Public devtools data model; the renderer's internal devtools hook |
| `src/DevtoolsPanel.res` | Public in-page devtools panel (Xote UI in a shadow root) |
| `lens/` | The `xote-lens` CLI and MCP server (plain Node ESM; `src/session.mjs` is the headless page, `src/server.mjs` the DOM-less server render, `src/check.mjs` the static findings) |
| `tests/consumer/` | Fixture package that compiles against the published surface |
| `ppx/ppx.ml` | The `@xote.component` fine-grained PPX (vendored OCaml 4.06 AST + rewriter) |
| `ppx/example/` | Standalone PPX consumer project; `verify.mjs` is its jsdom regression suite (`npm run ppx:test`). `src/Store.res` is deliberately a *second* file, so its helpers model the cross-module reads detection cannot follow |
| `ppx/postinstall.js` | Selects/installs the prebuilt PPX binary at npm install time |
| `rescript.json` | ReScript compiler configuration (`namespace: true`) |
| `vite.config.js` | Library build configuration |

### Common Pitfalls

- **Forgetting to compile**: `.res.mjs` files are generated - edit `.res` files, not `.res.mjs`
- **Adding a value to a public module**: it is invisible until the module's `.resi` declares it. That is the point - decide whether it is API before exporting it.
- **`%raw` capturing a ReScript binding**: write raw JavaScript as a self-contained function literal (`let f: string => unit = %raw(\`function (x) { ... }\`)`). Referring to a surrounding binding by name works until the compiler inlines or renames it, and then breaks at runtime with a `ReferenceError`.
- **Effect return type**: Effects must return `option<unit => unit>`, not `unit`. Return `None` when no cleanup is needed.
- **Signal reads in effects**: Use `Signal.get` (creates dependency) vs `Signal.peek` (no dependency). Using `get` inside an effect will re-run the effect when the signal changes.
- **Owner disposal**: Reactive state is released per region by the reconciler (`RuntimeOwner.disposeOwner` on the row or pass owner), not per DOM node — anything the renderer creates for a row must be created while that row's owner is current (`RuntimeOwner.runWithOwner`), or nothing will ever dispose it
- **Router init**: `Router.init()` must be called before any routing functions on the client. For SSR, use `Router.initSSR(~pathname, ())` instead to avoid accessing browser APIs.
- **Boolean attributes**: Use string `"true"`/`"false"` - the `setAttrOrProp` function handles the conversion to proper DOM behavior. To *remove* an attribute reactively, use the optional helpers (`View.optionalComputedAttr(key, () => ... ? Some("") : None)`) rather than adding the key to `RuntimeAttr.booleanAttributes`
- **SSR state cleanup**: Call `SSRState.clear()` between multiple renders on the server to reset the state registry

### Code Style

- Follow existing patterns in the codebase
- Use `/* */` comments (ReScript style), not `//` for documentation comments
- Source files in `src/` use bare module names; ReScript namespacing handles the `Xote.` prefix at the consumer
- Keep the public API minimal — a value is public only if a `.resi` declares it
- Prefer structural types over nominal when possible in ReScript

### Testing Changes

The project has a test suite using the [zekr](https://github.com/nicholasgasior/zekr) framework. Verify changes by:

1. Successful ReScript compilation (`npm run res:build`)
2. Run tests (`npm run test`) - this includes the public API guardrails
3. Successful Vite build (`npm run build`)
4. Manual testing with demo apps (`npm run dev`)
5. For SSR changes, check the `examples/ssr/` setup
6. For PPX or `View.child`/`View.tracked` changes, run the end-to-end suite: `npm run ppx:test` (needs `ocamlopt`)

#### Test Files

| File | Purpose |
|------|---------|
| `tests/Component_test.res` | Component rendering |
| `tests/Context_test.res` | Context scoping across renders, updates, effects, SSR and hydration |
| `tests/Resource_test.res` | Resources and `View.Suspense` (async suite, run by `tests/AsyncTests.res`): settling, races, failures, holding mounts, nesting, release, SSR |
| `tests/Portal_test.res` | `View.Portal`: target and default target, release, reactivity, context, mount timing, error boundaries, SSR and hydration |
| `tests/Lifecycle_test.res` | Element refs, `onMount` and `onCleanup`: timing, ownership, templates, boundaries, SSR and hydration |
| `tests/ErrorBoundary_test.res` | `View.ErrorBoundary`: synchronous and later failures, release of the failed subtree, reset, nesting, SSR |
| `tests/Hydration_test.res` | Hydration logic |
| `tests/JSX_test.res` | JSX transform |
| `tests/MaybeSignal_test.res` | `MaybeSignal` helpers and the deprecated `Prop` alias |
| `tests/KeyedList_test.res` | Keyed list reconciliation |
| `tests/Probe_test.res` | `View.probe` hidden-read detection (reports, false positives, dedupe) |
| `tests/DevtoolsPanel_test.res` | `DevtoolsPanel` (async suite): launcher, unmount, its own nodes hidden, idle panel emits nothing, timeline, node detail with `why` |
| `tests/Devtools_test.res` | `Devtools`: scopes, keyed passes, DOM writes, probes, caught failures, budgets, `why`, snapshots, leaks and `mute` |
| `tests/Route_test.res` | Route matching |
| `tests/SSR_test.res` | Server-side rendering |
| `tests/SSRState_test.res` | State serialization |
| `tests/PublicApi_test.res` | Documented API stays usable from inside the package |
| `tests/PublicExports_test.mjs` | JS export surface of each public module (snapshot) |
| `tests/consumer/` | Public API boundary as a downstream package sees it (`allowed/`, `deprecated/`, `forbidden/`) |
