module Route = Route

// Browser location type
type location = {
  pathname: string,
  search: string,
  hash: string,
}

// ============================================================================
// GLOBAL SINGLETON STATE MANAGEMENT
// ============================================================================
// This ensures all Xote Router instances share the same state, even when
// multiple copies of Xote are bundled (e.g., component library + app).
// We use JavaScript's Symbol.for() to create a globally unique key that
// all bundles will share.

// Type for the global router state stored in globalThis
type globalRouterState = {
  location: Signal.t<location>,
  basePath: ref<string>,
  mutable initialized: bool,
  mutable popStateHandler: option<DomTypes.event => unit>,
}

// Raw accessors are written as function literals so they never capture a
// surrounding ReScript binding - the compiler is free to rename or inline those.
let readGlobalState: unit => option<globalRouterState> = %raw(`function () {
  return globalThis[Symbol.for("xote.router.state")]
}`)

let writeGlobalState: globalRouterState => unit = %raw(`function (state) {
  globalThis[Symbol.for("xote.router.state")] = state
}`)

// Get or create the global router state
// This function is idempotent - safe to call multiple times
let getGlobalState = (): globalRouterState => {
  // Check if global state exists
  // We use Symbol.for() inline to ensure the same symbol across all Xote bundles
  switch readGlobalState() {
  | Some(state) => state
  | None => {
      // Create new global state
      let state: globalRouterState = {
        location: Signal.make({
          pathname: "/",
          search: "",
          hash: "",
        }),
        basePath: ref("/"),
        initialized: false,
        popStateHandler: None,
      }

      // Store in globalThis using the same symbol
      writeGlobalState(state)
      state
    }
  }
}

// Convenience accessors for global state
// These replace the old module-level state variables
let location = (): Signal.t<location> => getGlobalState().location
let basePath = (): ref<string> => getGlobalState().basePath

let warnNotInitialized: string => unit = %raw(`function (methodName) {
  console.warn(
    '[Xote Router] ' + methodName + ' called before Router.init(). ' +
    'Make sure to call Router.init() at your app entry point. ' +
    'This may cause incorrect routing behavior.'
  )
}`)

// Warn if Router is used before initialization
let warnIfNotInitialized = (methodName: string): unit => {
  let state = getGlobalState()
  if !state.initialized {
    warnNotInitialized(methodName)
  }
}

// Normalize base path: ensure starts with "/", no trailing "/"
// Examples: "" → "/", "project" → "/project", "/project/" → "/project"
let normalizeBasePath = (path: string): string => {
  if path == "" || path == "/" {
    "/"
  } else {
    let withLeading = if String.startsWith(path, "/") {
      path
    } else {
      "/" ++ path
    }
    if String.endsWith(withLeading, "/") {
      String.slice(withLeading, ~start=0, ~end=String.length(withLeading) - 1)
    } else {
      withLeading
    }
  }
}

// Strip base path from browser pathname to get app-relative path
// Examples (base="/project"): "/project/home" → "/home", "/project" → "/"
let stripBasePath = (pathname: string): string => {
  let base = basePath().contents
  if base == "/" {
    pathname
  } else if pathname == base {
    "/"
  } else if String.startsWith(pathname, base ++ "/") {
    String.slice(pathname, ~start=String.length(base))
  } else {
    pathname // Pass through if doesn't match base
  }
}

// Add base path to app-relative pathname for browser history
// Examples (base="/project"): "/home" → "/project/home", "/" → "/project"
let addBasePath = (pathname: string): string => {
  let base = basePath().contents
  if base == "/" {
    pathname
  } else if pathname == "/" {
    base
  } else {
    base ++ pathname
  }
}

let parseTarget = (to: string): location => {
  let hashParts = to->String.split("#")
  let beforeHash = hashParts->Array.get(0)->Option.getOr("")
  let hash = switch hashParts->Array.get(1) {
  | Some(value) => "#" ++ value
  | None => ""
  }

  let searchParts = beforeHash->String.split("?")
  let pathname = searchParts->Array.get(0)->Option.getOr("/")
  let search = switch searchParts->Array.get(1) {
  | Some(value) => "?" ++ value
  | None => ""
  }

  {pathname, search, hash}
}

let targetToHref = (target: location): string => {
  addBasePath(target.pathname) ++ target.search ++ target.hash
}

// External bindings for History API
type historyState

@val @scope(("window", "history"))
external pushState: (historyState, string, string) => unit = "pushState"

@val @scope(("window", "history"))
external replaceState: (historyState, string, string) => unit = "replaceState"

@val @scope("window")
external historyState: Nullable.t<historyState> = "history.state"

// Scroll position helpers
let getScrollPosition = (): (float, float) => {
  let x: float = %raw(`window.scrollX || window.pageXOffset || 0`)
  let y: float = %raw(`window.scrollY || window.pageYOffset || 0`)
  (x, y)
}

@val @scope("window") external scrollTo: (float, float) => unit = "scrollTo"

@val @scope("globalThis") external queueMicrotask: (unit => unit) => unit = "queueMicrotask"

let scrollHashIntoView: string => unit = %raw(`function (hash) {
  if (!hash) {
    return;
  }

  const id = decodeURIComponent(hash.startsWith("#") ? hash.slice(1) : hash);
  const target = document.getElementById(id);
  if (target && typeof target.scrollIntoView === "function") {
    target.scrollIntoView();
  }
}`)

let scrollAfterNavigation = (hash: string): unit => {
  if hash == "" {
    scrollTo(0.0, 0.0)
  } else {
    queueMicrotask(() => scrollHashIntoView(hash))
  }
}

// Create history state with scroll position
let makeHistoryState: (float, float) => historyState = %raw(`function (scrollX, scrollY) {
  return { scrollX: scrollX, scrollY: scrollY }
}`)

let emptyHistoryState = (): historyState => {
  %raw(`({})`)
}

let historyScrollX: historyState => Nullable.t<float> = %raw(`function (state) {
  return state && state.scrollX
}`)

let historyScrollY: historyState => Nullable.t<float> = %raw(`function (state) {
  return state && state.scrollY
}`)

// Extract scroll position from history state
let getScrollFromState = (state: historyState): option<(float, float)> => {
  switch (Nullable.toOption(historyScrollX(state)), Nullable.toOption(historyScrollY(state))) {
  | (Some(x), Some(y)) => Some((x, y))
  | _ => None
  }
}

// Save current scroll position to current history entry
let saveScrollPosition = (): unit => {
  let (x, y) = getScrollPosition()
  let state = makeHistoryState(x, y)
  let url: string = %raw(`window.location.href`)
  replaceState(state, "", url)
}

@val @scope("window")
external addEventListener: (string, DomTypes.event => unit) => unit = "addEventListener"

@send external preventDefault: DomTypes.event => unit = "preventDefault"

// Parse current browser location from window.location
// Strips base path from pathname to get app-relative path
let getCurrentLocation = (): location => {
  let browserPathname: string = %raw(`window.location.pathname`)
  {
    pathname: stripBasePath(browserPathname),
    search: %raw(`window.location.search`),
    hash: %raw(`window.location.hash`),
  }
}

// Initialize router - call this at app start
// This function is idempotent and safe to call multiple times.
// Subsequent calls will update the basePath and re-sync location.
//
// basePath: Optional base path for the app (e.g., "/project-name")
//           Routes will be relative to this base. Defaults to "/"
//
// IMPORTANT: In apps with nested Xote dependencies (e.g., component library + app),
// the app should call init() with the basePath. All Router instances across
// all bundles will share the same state via the global singleton.
let init = (~basePath as basePathArg: string="/", ()): unit => {
  let state = getGlobalState()

  // Normalize and update base path
  let normalizedBasePath = normalizeBasePath(basePathArg)
  state.basePath := normalizedBasePath

  // Set/update location from browser (with base path stripped)
  Signal.set(state.location, getCurrentLocation())

  // Only set up the popstate listener once
  // If already initialized, we don't add another listener
  if !state.initialized {
    let handlePopState = (_evt: DomTypes.event) => {
      Signal.set(location(), getCurrentLocation())

      // Restore scroll position from history state (for back/forward navigation)
      switch Nullable.toOption(historyState) {
      | Some(hState) =>
        switch getScrollFromState(hState) {
        | Some((x, y)) => scrollTo(x, y)
        | None => ()
        }
      | None => ()
      }
    }

    // Store handler reference in global state
    state.popStateHandler = Some(handlePopState)

    // Add the listener
    addEventListener("popstate", handlePopState)

    // Mark as initialized
    state.initialized = true
  }

  // Note: No cleanup/disposal needed for typical SPA scenarios
  // The popstate listener lives for the entire app lifetime
}

// Initialize router for server-side rendering
// Sets the base path and location signal without accessing browser APIs
// pathname: The app-relative path being rendered (e.g., "/docs/core-concepts/signals")
let initSSR = (
  ~basePath as basePathArg: string="/",
  ~pathname: string="/",
  ~search: string="",
  ~hash: string="",
  (),
): unit => {
  let state = getGlobalState()
  let normalizedBasePath = normalizeBasePath(basePathArg)
  state.basePath := normalizedBasePath
  Signal.set(state.location, {pathname, search, hash})
  state.initialized = true
}

// Imperative navigation - push new history entry
// pathname: App-relative path (will have base path added automatically)
let push = (pathname: string, ~search: string="", ~hash: string="", ()): unit => {
  warnIfNotInitialized("Router.push()")

  // Save current scroll position to current history entry before navigating
  saveScrollPosition()

  let newLocation = {pathname, search, hash}

  // Add base path for browser URL
  let browserPathname = addBasePath(pathname)
  let url = browserPathname ++ search ++ hash

  pushState(emptyHistoryState(), "", url)
  Signal.set(location(), newLocation)

  // Scroll to a fragment target when present, otherwise reset to top.
  scrollAfterNavigation(hash)
}

// Imperative navigation - replace current history entry
// pathname: App-relative path (will have base path added automatically)
let replace = (pathname: string, ~search: string="", ~hash: string="", ()): unit => {
  warnIfNotInitialized("Router.replace()")

  let newLocation = {pathname, search, hash}

  // Add base path for browser URL
  let browserPathname = addBasePath(pathname)
  let url = browserPathname ++ search ++ hash

  replaceState(emptyHistoryState(), "", url)
  Signal.set(location(), newLocation)

  // Scroll to a fragment target when present, otherwise reset to top.
  scrollAfterNavigation(hash)
}

// Route definition for routes() component
type routeConfig = {
  pattern: string,
  render: Route.params => View.node,
}

// Single route component - renders if pattern matches
let route = (pattern: string, render: Route.params => View.node): View.node => {
  warnIfNotInitialized("Router.route()")

  /* Owned: the computed backs this node, so removing the node releases it. */
  let signal = RuntimeOwner.ownedComputed(() => {
    let loc = Signal.get(location())
    switch Route.match(pattern, loc.pathname) {
    | Match(params) => [render(params)]
    | NoMatch => []
    }
  })
  View.signalFragment(signal)
}

// Routes component - renders first matching route
let routes = (configs: array<routeConfig>): View.node => {
  warnIfNotInitialized("Router.routes()")

  let signal = RuntimeOwner.ownedComputed(() => {
    let loc = Signal.get(location())
    let matched = configs->Array.findMap(config => {
      switch Route.match(config.pattern, loc.pathname) {
      | Match(params) => Some(config.render(params))
      | NoMatch => None
      }
    })

    switch matched {
    | Some(node) => [node]
    | None => [] // No matching route - render nothing
    }
  })
  View.signalFragment(signal)
}

// Link component - handles navigation without page reload
let link = (
  ~to: string,
  ~attrs: array<(string, View.attrValue)>=[],
  ~children: array<View.node>=[],
  (),
): View.node => {
  warnIfNotInitialized("Router.link()")
  let target = parseTarget(to)

  let handleClick = (_evt: DomTypes.event) => {
    preventDefault(_evt)
    push(target.pathname, ~search=target.search, ~hash=target.hash, ())
  }

  Html.a(
    ~attrs=Array.concat(attrs, [View.attr("href", targetToHref(target))]),
    ~events=[("click", handleClick)],
    ~children,
    (),
  )
}

// JSX Link component
module Link = {
  /* Deprecated re-export, kept for existing `Router.Link.Prop.*` call sites.
   Use `MaybeSignal` directly. */
  module Prop = Prop

  type props<'class, 'id, 'style, 'target, 'ariaLabel, 'attrs> = {
    /* Required navigation prop */
    to: string,
    /* Common attributes - can be static or reactive */
    class?: 'class,
    id?: 'id,
    style?: 'style,
    target?: 'target,
    @as("aria-label") ariaLabel?: 'ariaLabel,
    /* Escape hatch for attributes with no prop of their own (`aria-current`,
     `rel`, `data-*`, ...), merged after them. Same values as
     `XoteJSX.Elements`'s `attrs`. */
    attrs?: array<(string, 'attrs)>,
    /* Event handlers */
    onClick?: DomTypes.event => unit,
    /* Children */
    children?: View.node,
  }

  /* Convert props to attrs array */
  let propsToAttrs = (props): array<(string, View.attrValue)> => {
    let attrs = []

    switch props.class {
    | Some(v) => attrs->Array.push(RuntimeJsxProp.toStringAttr("class", v))
    | None => ()
    }

    switch props.id {
    | Some(v) => attrs->Array.push(RuntimeJsxProp.toStringAttr("id", v))
    | None => ()
    }

    switch props.style {
    | Some(v) => attrs->Array.push(RuntimeJsxProp.toStringAttr("style", v))
    | None => ()
    }

    switch props.target {
    | Some(v) => attrs->Array.push(RuntimeJsxProp.toStringAttr("target", v))
    | None => ()
    }

    switch props.ariaLabel {
    | Some(v) => attrs->Array.push(RuntimeJsxProp.toStringAttr("aria-label", v))
    | None => ()
    }

    switch props.attrs {
    | Some(entries) =>
      RuntimeJsxProp.mergeAttrs(
        attrs,
        entries->Array.map(((key, value)) => RuntimeJsxProp.toAttrEntry(key, value)),
      )
    | None => attrs
    }
  }

  /* Extract children from props */
  let getChildren = (props): array<View.node> => {
    switch props.children {
    | Some(View.Fragment(children)) => children
    | Some(child) => [child]
    | None => []
    }
  }

  /* JSX component function */
  let make = (props): View.node => {
    warnIfNotInitialized("Router.Link")
    let target = parseTarget(props.to)

    let handleClick = (evt: DomTypes.event) => {
      preventDefault(evt)
      push(target.pathname, ~search=target.search, ~hash=target.hash, ())

      // Call user's onClick if provided
      switch props.onClick {
      | Some(handler) => handler(evt)
      | None => ()
      }
    }

    Html.a(
      ~attrs=Array.concat(propsToAttrs(props), [View.attr("href", targetToHref(target))]),
      ~events=[("click", handleClick)],
      ~children=getChildren(props),
      (),
    )
  }

  /* JSX transform functions */
  let jsx = make
  let jsxs = make
  let jsxKeyed = (props, ~key: option<string>=?, _: unit) => {
    switch key {
    | Some(key) => View.Keyed({key, identity: Obj.magic(props), child: make(props)})
    | None => make(props)
    }
  }
  let jsxsKeyed = jsxKeyed
}
