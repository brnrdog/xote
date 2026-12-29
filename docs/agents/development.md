# Development

Commands, key files, pitfalls, code style, tests, benchmarks, devtools and the documentation site. Part of the guide that starts in [`AGENTS.md`](../../AGENTS.md).

## ReScript Compilation
- `npm run res:build` - Compile ReScript to JavaScript
- `npm run res:clean` - Clean compiled ReScript files
- `npm run res:dev` - Watch mode for ReScript compilation

## Build & Development
- `npm run dev` - Start Vite dev server
- `npm run build` - Build library with Vite (outputs to `dist/`)
- `npm run preview` - Preview production build

## Testing
- `npm run test` - Compile ReScript, run the zekr suites, then the two public API guardrails. Tests are built on the [zekr](https://www.npmjs.com/package/zekr) framework (see `tests/Tests.res`; suites with asynchronous tests run from `tests/AsyncTests.res`, a separate entry because zekr's synchronous runner ends the process) and include snapshot fixtures under `tests/__snapshots__/`.
- `npm run test:exports` - Assert the JS export surface of each public module matches its snapshot.
- `npm run test:boundary` - Compile `tests/consumer` against a staged copy of the publishable package to check the public API boundary from outside.
- `npm run test:boundary:v13` - The same boundary probes plus native DOM class coercion and reactive mount/SSR/hydration on the exact released ReScript 13.0.0-alpha.8 compiler. Installs the compiler/runtime in a temporary directory, separately from the v12 Zekr suite.
- `npm run test:compat:v13` - Also compiles and runs the PPX example's runtime, golden and sitemap tests in that v13 toolchain. Build the native PPX first.

## PPX (`@xote.component`)
- `npm run ppx:build` - Compile the native PPX binary from `ppx/ppx.ml` (needs `ocamlopt`)
- `npm run ppx:test` - Build the PPX and run the end-to-end example verification (`ppx/example/`, jsdom)

## Devtools (`xote-lens`)
- `lens/` is the `xote-lens` package: a CLI and an MCP server over `Xote.Devtools`. It renders a component headlessly (jsdom), drives it with `--act`, and reports what each interaction wrote, ran and changed, with `why` chains and diagnostics. Its README lists every command.
- `npm run lens:test` - Build the ppx, link this repo into `lens/test/fixture`, and drive it through the CLI and the MCP server (needs `ocamlopt`).
- From inside any Xote project: `node <repo>/lens/bin/xote-lens.mjs render Counter --act "click #inc" --why "#value"`.

## Benchmarks
- `benchmarks/` holds a keyed-list benchmark that runs the same app in Xote, React, Vue and SolidJS and measures operation latency, startup, memory and payload. It is a self-contained npm project with its own `package.json`; see `benchmarks/README.md` for how to run it and `benchmarks/results/RESULTS.md` for the latest numbers.
- The Xote implementation (`benchmarks/apps/xote/BenchApp.res`) is compiled by the root ReScript project — `benchmarks/apps/xote` is listed in `rescript.json` `sources` as a dev directory, so `npm run res:build` covers it.
- CI runs the suite **only on pull requests carrying the `benchmark` label** (`.github/workflows/benchmark.yml`) and posts a `main` vs PR comment rendered by `scripts/benchmark-report.mjs`. Adding the label to an open PR starts the run — the workflow listens for `labeled` as well as pushes. It builds the PR's benchmark app against both libraries so only `src/` differs between the two columns, and runs them interleaved in one browser — see `benchmarks/README.md` for why position in the schedule would otherwise dominate the result.

## Documentation
- `npm run docs:start` - Start documentation site
- `npm run docs:build` - Build documentation site
- `npm run docs:serve` - Serve built documentation site

Note: the docs site is a real PPX consumer — its `res:build` compiles the PPX first, so building `docs-website/` locally requires `ocamlopt` on the `PATH` (any recent OCaml; CI uses 4.14 via apt `ocaml-nox`).

Docs pages are registered in one place, `docs-website/docs.pages.mjs`: each entry gives the page's sidebar section, title, URL, MDX file, lead sentence, older URLs that should redirect to it, and agent-layer facts. `scripts/generate-docs-index.mjs` (run by `res:build`) turns it into `src/DocsIndex.res`, which drives the routes, sidebar, previous/next links, the "On this page" list (the MDX's h2/h3 headings) and search (h2–h4); `scripts/prerender.mjs` imports it for the pre-rendered pages, redirect pages, Markdown copies and `/llms.txt`. To add a page, write `src/docs/<File>.mdx` and add an entry; don't hand-write routes or tables of contents. The docs site serves every page in two layers: a short human layer and a complete agent layer, switched in the header (`DocsLayer.res`, remembered per visitor, forced with `?layer=agent`). The agent layer shows the entry's `agent` facts, then the page's agent version when one exists — `src/docs/agent/<File>.mdx`, picked up by file name — and appends its `api` reference MDX. Agent versions are written for coding agents, not copied from the human page: they follow a fixed outline (Summary, Availability, Rules, API, Patterns, Anti-patterns, Edge cases, SSR and hydration, Verify, Related), use the terms defined in the agent-only Glossary page (`src/docs/GlossaryDoc.mdx`), mark features that are only in a pre-release, and use only compiled, verified code. Their heading ids get an `agent-` prefix (a rehype plugin in `vite.config.js`), so a same-page link to `## Rules` is `#agent-rules`. `build:prerender` writes a plain-Markdown copy of each docs page (its agent version when it has one) next to its HTML (`/docs/learn/signals.md`, `/docs/index.md`) and an `/llms.txt` index. Features new in the upcoming release (7.2) are badged for readers: `isNew: true` on a page entry adds a "New" pill in the sidebar and a "New in 7.2" pill on the page title, and `<New />` in MDX (on its own line under a heading, or inline) marks a section or a mention (`src/NewBadge.res` holds the version). Agent pages instead state availability in their Availability section. Docs code samples use the `@xote.component` style (inline `Signal.get`, bare `{…}` children); demos in `src/demos/` are registered by name in `MdxDocs.components`, and the code shown next to a demo must match it. Styling is split between `src/styles.css` (design tokens at the top, MDX content and demo styles) and `src/site.css` (shell, home page, docs layers).

## Build Artifacts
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

## ReScript Configuration

- **Build system**: ReScript compiler v12+ with `esmodule` output format
- **Output**: In-source compilation (`.res.mjs` files alongside `.res` files)
- **Namespacing**: `namespace: true` in `rescript.json` automatically scopes every module under `Xote`. The public API is defined by the `.resi` interface files in `src/` — see [Public API Boundary](public-api.md#public-api-boundary).
- **Dependencies**: `rescript-signals` ^3.3.0 (the only runtime dependency). 3.3 is the release that holds computed failures and adds `Async`, which Xote re-exports as `Xote.Async` and builds `Resource` on.
- **JSX**: ReScript JSX v4 configured with `module: "XoteJSX"` (generic JSX transform). Consumers must mirror this in their own `rescript.json`.

## Before Making Changes

1. **Compile first**: Always run `npm run res:build` before testing or building
2. **Understand the module boundary**: The public surface is what the `.resi` files in `src/` declare — see [Public API Boundary](public-api.md#public-api-boundary). Widening one is an API change; run `npm run test:exports` and `npm run test:boundary` after touching any of them.

## Making Changes

1. Edit `.res` source files in `src/`
2. Run `npm run res:build` to compile
3. Check for compiler errors - ReScript has a strict type system
4. Run `npm run dev` to test in browser if needed

## Key Files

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

## Common Pitfalls

- **Forgetting to compile**: `.res.mjs` files are generated - edit `.res` files, not `.res.mjs`
- **Adding a value to a public module**: it is invisible until the module's `.resi` declares it. That is the point - decide whether it is API before exporting it.
- **`%raw` capturing a ReScript binding**: write raw JavaScript as a self-contained function literal (`let f: string => unit = %raw(\`function (x) { ... }\`)`). Referring to a surrounding binding by name works until the compiler inlines or renames it, and then breaks at runtime with a `ReferenceError`.
- **Effect return type**: Effects must return `option<unit => unit>`, not `unit`. Return `None` when no cleanup is needed.
- **Signal reads in effects**: Use `Signal.get` (creates dependency) vs `Signal.peek` (no dependency). Using `get` inside an effect will re-run the effect when the signal changes.
- **Owner disposal**: Reactive state is released per region by the reconciler (`RuntimeOwner.disposeOwner` on the row or pass owner), not per DOM node — anything the renderer creates for a row must be created while that row's owner is current (`RuntimeOwner.runWithOwner`), or nothing will ever dispose it
- **Router init**: `Router.init()` must be called before any routing functions on the client. For SSR, use `Router.initSSR(~pathname, ())` instead to avoid accessing browser APIs.
- **Boolean attributes**: Use string `"true"`/`"false"` - the `setAttrOrProp` function handles the conversion to proper DOM behavior. To *remove* an attribute reactively, use the optional helpers (`View.optionalComputedAttr(key, () => ... ? Some("") : None)`) rather than adding the key to `RuntimeAttr.booleanAttributes`
- **SSR state cleanup**: Call `SSRState.clear()` between multiple renders on the server to reset the state registry

## Code Style

- Follow existing patterns in the codebase
- Use `/* */` comments (ReScript style), not `//` for documentation comments
- Source files in `src/` use bare module names; ReScript namespacing handles the `Xote.` prefix at the consumer
- Keep the public API minimal — a value is public only if a `.resi` declares it
- Prefer structural types over nominal when possible in ReScript

## Testing Changes

The project has a test suite using the [zekr](https://github.com/nicholasgasior/zekr) framework. Verify changes by:

1. Successful ReScript compilation (`npm run res:build`)
2. Run tests (`npm run test`) - this includes the public API guardrails
3. Successful Vite build (`npm run build`)
4. Manual testing with demo apps (`npm run dev`)
5. For SSR changes, check the `examples/ssr/` setup
6. For PPX or `View.child`/`View.tracked` changes, run the end-to-end suite: `npm run ppx:test` (needs `ocamlopt`)

### Test Files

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

## Reference Documentation

- **Technical deep-dive**: See `docs/TECHNICAL_OVERVIEW.md` for detailed architecture
- **Changelog**: See `docs/CHANGELOG.md` for version history
- **SSR example**: `examples/ssr/` - Full SSR + hydration setup
- **rescript-signals**: https://brnrdog.github.io/rescript-signals - The reactive primitives library
- **TC39 Signals proposal**: https://github.com/tc39/proposal-signals
- **ReScript JSX**: https://rescript-lang.org/docs/manual/latest/jsx
