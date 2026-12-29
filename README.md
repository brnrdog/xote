<p>
  <a href="https://xote.dev/">
    <picture>
      <source media="(prefers-color-scheme: dark)" srcset="docs/banner.svg">
      <source media="(prefers-color-scheme: light)" srcset="docs/banner-light.svg">
      <img src="docs/banner.svg" alt="xote - Modern, type-safe UI. Fine-grained by design." width="440" />
    </picture>
  </a>
</p>

<p>
  <a href="https://www.npmjs.com/package/xote"><img src="https://img.shields.io/npm/v/xote" alt="NPM Version" /></a>
  <a href="https://bundlejs.com/?q=xote"><img src="https://img.shields.io/bundlejs/size/xote?label=gzipped" alt="Bundle size (gzip)" /></a>
</p>

Xote is a lightweight [ReScript](https://rescript-lang.org/) library for building web UIs with fine-grained reactivity and JSX. Components run once; only the parts of the DOM that read a signal update. No virtual DOM.

- **Signals, computeds and effects** with automatic dependency tracking, close to the [TC39 Signals proposal](https://github.com/tc39/proposal-signals)
- **JSX components** compiled into fine-grained reactive DOM updates
- **Batteries included:** router, async values, context, MDX, and server-side rendering with hydration
- **Small and fast:** see the [benchmarks](benchmarks/README.md)

**[Read the documentation →](https://xote.dev/docs)**

## Compiler compatibility

Xote's DOM boundary uses `Xote.DomTypes.node` and `Xote.DomTypes.event`. The renderer handles text nodes, comments and fragments as well as elements, so its native node type is deliberately not restricted to `Element`. In ReScript 13, independently bound native classes can be safely coerced with `:>`; no cast is needed at runtime.

The old ReScript 12 `Dom.element` / `Dom.event` types have been removed from ReScript 13. This changes explicitly annotated DOM callbacks, refs and containers: update them to Xote's types or use the appropriate typed boundary in your DOM binding. Existing inferred JSX callbacks continue to infer Xote's event type. If you need the exact old nominal DOM types, stay on the preceding Xote release. The v12 test suite still uses Zekr 1.x; a separate released-package consumer check compiles and exercises mount, SSR and hydration on ReScript 13.0.0-alpha.8.

## Quick start

Install Xote in a ReScript 12 project (also tested with ReScript 13.0.0-alpha.8):

```bash
npm install xote
```

Enable it in `rescript.json`:

```json
{
  "dependencies": ["xote"],
  "jsx": { "version": 4, "module": "XoteJSX" },
  "ppx-flags": ["xote/ppx/ppx"],
  "compiler-flags": ["-open Xote"]
}
```

Write a component in `src/Counter.res`:

```rescript
let count = Signal.make(0)

@xote.component
let make = () =>
  <div>
    <p> {"Count: "} {Signal.get(count)} </p>
    <button onClick={_ => Signal.update(count, n => n + 1)}> {"Increment"} </button>
  </div>
```

And mount it from `src/Main.res`:

```rescript
View.mountById(<Counter />, "app")
```

When `count` changes, only the text that reads it updates. The full walkthrough, including Vite setup and troubleshooting, is in the [Quick start guide](https://xote.dev/docs/quick-start).

## Learn more

- [Thinking in signals](https://xote.dev/docs/thinking-in-signals): the one idea behind Xote
- [Tutorial](https://xote.dev/docs/tutorial): build a small app step by step
- [Guides](https://xote.dev/docs/guides/forms): forms, data fetching, styling, testing, deploying
- [API reference](https://xote.dev/docs/api/signal)
- [Using from JavaScript](https://xote.dev/docs/javascript)
- [Comparisons](https://xote.dev/docs/comparisons/react) with React and SolidJS

## Contributing

See [`AGENTS.md`](AGENTS.md) for the workflow and where the architecture is documented, and [`docs/RELEASING.md`](docs/RELEASING.md) for how releases are published.

## License

LGPL v3
