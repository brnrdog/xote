# Components, JSX, router and SSR

The behaviour behind the component syntaxes, the PPX, the router, SSR and hydration, and attributes. Part of the guide that starts in [`AGENTS.md`](../../AGENTS.md).

## Component System

Components are functions returning `node` types. The virtual node types are:
- `Text(string)` - Static text
- `SignalText(Signal.t<string>)` - Reactive text
- `Element({tag, attrs, events, children})` - HTML elements
- `Fragment(array<node>)` - Static grouping
- `SignalFragment(Signal.t<array<node>>)` - Reactive grouping (replaces children on change)
- `LazyComponent(unit => node)` - Deferred evaluation
- `KeyedList({signal, keyFn, renderItem})` - Efficient list reconciliation with key-based identity

Xote supports **two syntax styles**:

### Function-based API (Component module)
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

### The `@xote.component` PPX (recommended; semantics not yet frozen)

`@xote.component` (implemented by the native PPX in `ppx/ppx.ml`, enabled by consumers via `"ppx-flags": ["xote/ppx/ppx"]`) is the recommended way to write components. Its semantics are **not frozen** — the per-file opt-in, `View.child`'s untyped child position, and never-thunking user-component props are all still open (see "Not settled yet" in `ppx/README.md`). It derives the props record exactly like `@jsx.component` (which it emits under the hood, so its one-component-per-module rule applies) **and** decomposes the returned JSX into fine-grained reactive leaves:

- an attribute or `<View.Text/Int/Float/Bool>` child that *eagerly* reads a signal is thunked, so only that leaf re-runs;
- a **bare `{…}` child** (scalar, signal read, array, node) is wrapped in `View.child`, which coerces it at runtime — no value-primitive ceremony;
- an `if`/`switch` in child position is wrapped in `View.tracked`, tracking only the condition/scrutinee (including reads in `when` guards); leaves inside branches stay fine-grained;
- values that are already reactive (a `() => …` thunk, a `Computed`, `Prop.reactive(…)`) are left alone — the annotation is a safe drop-in;
- **user-component props are never thunked**: `<Card label={Signal.get(x)} />` is a deliberate one-shot read; pass the signal itself for a reactive prop. Children and JSX-valued props of user components are still decomposed.

Detection covers `Signal.get` **and** `MaybeSignal.get`/`Prop.get`, counts an `Async.isPending(fn)` call as a read (it runs `fn` at once, tracked), and follows aliases (`let g = Signal.get`, `module S = Signal`, `open Signal`), local reactive helpers, and helpers in a module declared in the same file. It is still syntactic, so reads hidden behind an **imported** helper, or hoisted into a plain `let` binding (`let label = Signal.get(count)->Int.toString`), compile to static one-shot values; the escape hatch is to wrap the value in `() => …` yourself.

Those remaining cases are no longer silent. A value leaf whose expression contains a call the PPX cannot resolve is emitted wrapped in `View.probe`: on its **first** evaluation it runs inside a throwaway computed and, if that computed subscribed to anything, a warning naming the source location is logged (and the value is read back through the computed, so an enclosing `tracked` block's dependencies are unchanged). No dependencies means no warning and no behaviour change, so there are no false positives. Each site is probed once — later evaluations are a plain call — and probing is skipped entirely when `globalThis.__XOTE_DEV__` or `process.env.NODE_ENV` says production. Full rules and limitations: `ppx/README.md`. The npm package ships the PPX as prebuilt per-platform binaries selected by the `ppx/ppx` launcher; Xote's own `src/` never uses the annotation.

### JSX Syntax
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

## Router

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

## SSR & Hydration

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

## Attribute & Property Handling

The internal `RuntimeDom.setAttrOrProp` helper handles the distinction between HTML attributes and DOM properties:
- `value`, `checked`, `disabled` are set as DOM properties (not attributes)
- Boolean attributes (`checked`, `disabled`, `required`, `readonly`, `multiple`, `draggable`, `hidden`, `contenteditable`, `spellcheck`, `autofocus`) are added or removed based on whether the serialized value is `"true"`. ARIA attributes are deliberately **not** on that list — they are enumerated, so `aria-expanded`, `aria-selected`, and `aria-hidden` render their literal `"true"`/`"false"` value
- A **missing value removes the attribute**: `None` from an optional attribute, or a `null`/`undefined` coming out of an untyped JSX value, calls `removeAttribute` (or resets the property for `value`/`checked`/`disabled`) instead of writing the string `"undefined"`. This is what presence-based styling needs — `data-checked:bg-primary` compiles to `[data-checked]`, so an attribute that is always present, even as `""`, always matches
- All other attributes use `setAttribute`

`View.attrValue` therefore has six variants: `Static`/`SignalValue`/`Compute` over `string`, and `OptionalStatic`/`OptionalSignalValue`/`OptionalCompute` over `option<string>`. Consumers may match on them, but renderers do not — the internal `RuntimeNode.resolveAttr` reduces any of them to `ReadStatic(Nullable.t<string>)` (a value known up front) or `ReadReactive(unit => Nullable.t<string>)` (a read that must run inside an effect), and `RuntimeNode.peekAttr` returns the current value untracked for SSR. `RuntimeRender`, `Hydration` and `SSR` all go through those two, so a new variant only has to be handled once.
