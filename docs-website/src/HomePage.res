// ---- Browser bindings ----
@val external setTimeout: (unit => unit, int) => int = "setTimeout"
@val external clearTimeout: int => unit = "clearTimeout"

let copyToClipboard = (_text: string) => {
  let _ = %raw(`(() => { try { navigator.clipboard && navigator.clipboard.writeText(_text) } catch (_) {} })()`)
}


// "7.2.0-beta.2" -> "Xote 7.2 beta"
let releaseName = {
  let version = RepoData.latestVersion
  let short = version->String.split(".")->Array.slice(~start=0, ~end=2)->Array.join(".")
  let channel = if version->String.includes("beta") {
    " beta"
  } else if version->String.includes("rc") {
    " RC"
  } else {
    ""
  }
  "Xote " ++ short ++ channel
}

// ---- Shared pieces ----

// The npm install line, with a copy button that confirms for a moment.
module InstallCopy = {
  @xote.component
  let make = () => {
    let copied = Signal.make(false)
    let timer = ref(None)

    let copy = _ => {
      copyToClipboard("npm install xote")
      Signal.set(copied, true)
      timer.contents->Option.forEach(clearTimeout)
      timer := Some(setTimeout(() => Signal.set(copied, false), 1600))
      PostHog.capture("install_copied")
    }

    <div class="install">
      <span class="install-prompt" ariaHidden=true> {View.text("$")} </span>
      <span class="install-command"> {View.text("npm install xote")} </span>
      <button
        type_="button"
        class="install-copy"
        ariaLabel={Signal.get(copied) ? "Copied" : "Copy install command"}
        onClick={copy}>
        {Signal.get(copied) ? View.text("✓") : View.text("Copy")}
      </button>
    </div>
  }
}

let ringIcon =
  <svg width="14" height="14" viewBox="0 0 14 14" ariaHidden=true>
    <circle cx="7" cy="7" r="6" fill="none" stroke="currentColor" strokeWidth="1.2" />
    <circle class="section-eyebrow-dot" cx="7" cy="7" r="2.6" />
  </svg>

// The shared heading for every home section: eyebrow, two-tone title, and a
// short paragraph (plus an optional link) on the right.
module SectionHead = {
  type props = {
    label: string,
    title: string,
    titleMuted: string,
    body: string,
    link?: (string, string),
  }

  let make = (props: props) => {
    <div class="section-head">
      <div class="section-head-main">
        <span class="section-eyebrow"> ringIcon <span> {View.text(props.label)} </span> </span>
        <h2 class="section-title">
          {View.text(props.title ++ " ")}
          <span class="section-title-muted"> {View.text(props.titleMuted)} </span>
        </h2>
      </div>
      <div class="section-head-side">
        <p> {View.text(props.body)} </p>
        {switch props.link {
        | Some((to, label)) =>
          Router.link(
            ~to,
            ~attrs=[View.attr("class", "text-link")],
            ~children=[View.text(label ++ " →")],
            (),
          )
        | None => View.fragment([])
        }}
      </div>
    </div>
  }
}

// ---- Hero ----
module Hero = {
  type props = {}

  let make = (_props: props) => {
    <section class="home-hero" ariaLabel="Introduction">
      <div class="hero-rings" ariaHidden=true />
      <div class="hero-inner">
        {Router.link(
          ~to="/docs/changelog",
          ~attrs=[View.attr("class", "hero-release")],
          ~children=[View.text(releaseName ++ " is out — see what’s new →")],
          (),
        )}
        <h1 class="hero-title">
          {View.text("Signals,")}
          <br />
          {View.text("all the way down.")}
        </h1>
        <p class="hero-lead">
          {View.text(
            "Build applications with fine-grained reactivity while leveraging a robust type system with ReScript.",
          )}
        </p>
        <div class="hero-actions">
          {View.element(
            "span",
            ~events=[("click", _ => PostHog.capture("get_started_clicked"))],
            ~children=[
              Router.link(
                ~to="/docs",
                ~attrs=[View.attr("class", "btn-pill btn-ink btn-lg")],
                ~children=[View.text("Get started →")],
                (),
              ),
            ],
            (),
          )}
          <InstallCopy />
        </div>
      </div>
    </section>
  }
}

// ---- Examples: three small programs, each running live next to its code ----

let stopwatchCode = `module Clock = {
  @xote.component
  let make = (~ms: Signal.t<int>, ~renders: ref<int>) => {
    renders := renders.contents + 1 // counts every run of this body
    <div>
      // The dial's sweep follows --ms, in CSS
      <div class="dial" style={\`--ms: \${Int.toString(Signal.get(ms))}\`}>
        <strong> {Time.format(Signal.get(ms))} </strong>
      </div>
      <p>
        {\`\${Int.toString(Signal.get(ms) / 10)} updates\`}
        {\` · rendered \${Int.toString(renders.contents)} time\`}
      </p>
    </div>
  }
}

@xote.component
let make = () => {
  let ms = Signal.make(0)
  let running = Signal.make(false)
  let renders = ref(0)

  // Runs again when running changes; its cleanup stops the old timer
  Effect.run(() =>
    if Signal.get(running) {
      let id = setInterval(() => Signal.update(ms, t => t + 10), 10)
      Some(() => clearInterval(id))
    } else {
      None
    }
  )

  <div>
    <Clock ms renders />
    <button onClick={_ => Signal.update(running, on => !on)}>
      {Signal.get(running) ? "Pause" : Signal.get(ms) == 0 ? "Start" : "Resume"}
    </button>
  </div>
}`

let billCode = `module Stepper = {
  @xote.component
  let make = (~label: string, ~value: Signal.t<int>, ~step: int) => {
    let change = by => Signal.update(value, n => Math.Int.max(n + by, step))
    <div>
      {label}
      <button onClick={_ => change(-step)}> {"−"} </button>
      {Int.toString(Signal.get(value))}
      <button onClick={_ => change(step)}> {"+"} </button>
    </div>
  }
}

let bill = Signal.make(80)
let tip = Signal.make(15)
let people = Signal.make(3)

// No dependency lists: a computed tracks what it reads
let total = Computed.make(() =>
  Int.toFloat(Signal.get(bill)) *. (1.0 +. Int.toFloat(Signal.get(tip)) /. 100.0)
)
let each = Computed.make(() =>
  Signal.get(total) /. Int.toFloat(Signal.get(people))
)

@xote.component
let make = () =>
  <div>
    <Stepper label="Bill" value=bill step=5 />
    <Stepper label="Tip %" value=tip step=5 />
    <Stepper label="People" value=people step=1 />
    <p>
      <strong> {\`\${Money.format(Signal.get(each))} each\`} </strong>
      {\`of \${Money.format(Signal.get(total))}\`}
    </p>
  </div>`

let leaderboardCode = `// Sorted again whenever a score changes
let ranked = Computed.make(() =>
  Players.all->Array.toSorted((a, b) =>
    Int.compare(Signal.get(b.score), Signal.get(a.score))
  )
)

let votes = Computed.make(() =>
  Players.all->Array.reduce(0, (sum, player) => sum + Signal.get(player.score))
)

// Rendered after the list, so every row has rendered by then
module Tally = {
  @xote.component
  let make = (~renders: ref<int>) =>
    <p>
      {\`\${Int.toString(Signal.get(votes))} votes\`}
      {\` · rows rendered \${Int.toString(renders.contents)} times\`}
    </p>
}

@xote.component
let make = () => {
  let renders = ref(0)
  <div>
    <ol>
      {View.eachWithKey(ranked, player => player.name, player => {
        renders := renders.contents + 1 // once per row, not per move
        // The score bar's length comes from --score, in CSS
        <li style={\`--score: \${Int.toString(Signal.get(player.score))}\`}>
          <span class="avatar"> {String.charAt(player.name, 0)} </span>
          {player.name}
          <button onClick={_ => Signal.update(player.score, n => n + 1)}>
            {\`\${Int.toString(Signal.get(player.score))} pts\`}
          </button>
        </li>
      })}
    </ol>
    <Tally renders />
  </div>
}`

let asyncCode = `module Forecast = {
  @xote.component
  let make = (~weather: Signal.t<Weather.reading>) =>
    // Dimmed while the next city's weather is on its way
    <div class={Async.isPending(() => Signal.get(weather)) ? "dimmed" : ""}>
      // Read like any signal: no loading state to match on
      <strong> {Signal.get(weather)->Weather.summary} </strong>
      {Signal.get(weather)->Weather.details}
    </div>
}

@xote.component
let make = () => {
  let city = Signal.make(Weather.newYork)

  // A signal of the weather itself: fetches again when city changes
  let weather = Async.make(() => Weather.get(Signal.get(city)))

  <div>
    <Weather.Picker city />
    // A failed fetch lands here
    <View.ErrorBoundary
      fallback={(_error, _reset) => <p> {"Couldn’t load the weather."} </p>}>
      // Shown until the first reading arrives
      <View.Suspense fallback={<p> {"Loading…"} </p>}>
        <Forecast weather />
      </View.Suspense>
    </View.ErrorBoundary>
  </div>
}`

module StopwatchDemo = {
  module Clock = {
    @xote.component
    let make = (~ms: Signal.t<int>, ~renders: ref<int>) => {
      renders := renders.contents + 1
      <div class="demo-clock">
        <div class="demo-dial" style={`--ms: ${Int.toString(Signal.get(ms))}`}>
          <strong class="demo-clock-time"> {Time.format(Signal.get(ms))} </strong>
        </div>
        <p class="demo-meta">
          {`${Int.toString(Signal.get(ms) / 10)} updates`}
          {` · rendered ${Int.toString(renders.contents)} time`}
        </p>
      </div>
    }
  }

  @xote.component
  let make = () => {
    let ms = Signal.make(0)
    let running = Signal.make(false)
    let renders = ref(0)

    Effect.run(() =>
      if Signal.get(running) {
        let id = setInterval(() => Signal.update(ms, t => t + 10), 10)
        Some(() => clearInterval(id))
      } else {
        None
      }
    )

    <div class="demo-stopwatch">
      <Clock ms renders />
      <button
        type_="button"
        class="demo-stopwatch-toggle"
        onClick={_ => Signal.update(running, on => !on)}>
        {Signal.get(running) ? "Pause" : Signal.get(ms) == 0 ? "Start" : "Resume"}
      </button>
    </div>
  }
}

module BillDemo = {
  module Stepper = {
    @xote.component
    let make = (~label: string, ~value: Signal.t<int>, ~step: int) => {
      let change = by => Signal.update(value, n => Math.Int.max(n + by, step))
      <div class="demo-stepper">
        <span class="demo-meta"> {label} </span>
        <button
          type_="button"
          ariaLabel={`Less ${label}`}
          onClick={_ => change(-step)}>
          {"−"}
        </button>
        <strong> {Int.toString(Signal.get(value))} </strong>
        <button
          type_="button"
          ariaLabel={`More ${label}`}
          onClick={_ => change(step)}>
          {"+"}
        </button>
      </div>
    }
  }

  let bill = Signal.make(80)
  let tip = Signal.make(15)
  let people = Signal.make(3)

  let total = Computed.make(() =>
    Int.toFloat(Signal.get(bill)) *. (1.0 +. Int.toFloat(Signal.get(tip)) /. 100.0)
  )
  let each = Computed.make(() =>
    Signal.get(total) /. Int.toFloat(Signal.get(people))
  )

  @xote.component
  let make = () =>
    // The stack of paper behind the receipt is decoration, so the sample leaves it out.
    <div class="demo-receipt-stack">
    <div class="demo-bill">
      <Stepper label="Bill" value=bill step=5 />
      <Stepper label="Tip %" value=tip step=5 />
      <Stepper label="People" value=people step=1 />
      <p class="demo-bill-result">
        <strong> {`${Money.format(Signal.get(each))} each`} </strong>
        <span class="demo-meta"> {`of ${Money.format(Signal.get(total))}`} </span>
      </p>
    </div>
    </div>
}

module LeaderboardDemo = {
  let ranked = Computed.make(() =>
    Players.all->Array.toSorted((a, b) => Int.compare(Signal.get(b.score), Signal.get(a.score)))
  )

  let votes = Computed.make(() =>
    Players.all->Array.reduce(0, (sum, player) => sum + Signal.get(player.score))
  )

  module Tally = {
    @xote.component
    let make = (~renders: ref<int>) =>
      <p class="demo-meta">
        {`${Int.toString(Signal.get(votes))} votes`}
        {` · rows rendered ${Int.toString(renders.contents)} times`}
      </p>
  }

  @xote.component
  let make = () => {
    let renders = ref(0)
    <div class="demo-board">
      <ol class="demo-board-list">
        {View.eachWithKey(ranked, player => player.name, player => {
          renders := renders.contents + 1
          <li style={`--score: ${Int.toString(Signal.get(player.score))}`}>
            <span class="demo-board-avatar" ariaHidden=true> {String.charAt(player.name, 0)} </span>
            <span class="demo-board-name"> {View.text(player.name)} </span>
            <button
              type_="button"
              class="demo-chip"
              onClick={_ => Signal.update(player.score, n => n + 1)}>
              {`${Int.toString(Signal.get(player.score))} pts`}
            </button>
          </li>
        })}
      </ol>
      <Tally renders />
    </div>
  }
}

module AsyncDemo = {
  module Forecast = {
    @xote.component
    let make = (~weather: Signal.t<Weather.reading>) =>
      <div
        class={Async.isPending(() => Signal.get(weather)) ? "demo-profile dimmed" : "demo-profile"}>
        <strong class="demo-profile-name"> {Signal.get(weather)->Weather.summary} </strong>
        <span class="demo-meta"> {Signal.get(weather)->Weather.details} </span>
      </div>
  }

  @xote.component
  let make = () => {
    let city = Signal.make(Weather.newYork)
    let weather = Async.make(() => Weather.get(Signal.get(city)))

    <div class="demo-async">
      <Weather.Picker city />
      <View.ErrorBoundary
        fallback={(_error, _reset) =>
          <div class="demo-profile demo-profile-loading">
            <span class="demo-meta"> {"Couldn’t load the weather."} </span>
          </div>}>
        <View.Suspense
          fallback={<div class="demo-profile demo-profile-loading">
            <span class="demo-dot saving" />
            <span class="demo-meta"> {"Loading…"} </span>
          </div>}>
          <Forecast weather />
        </View.Suspense>
      </View.ErrorBoundary>
    </div>
  }
}

type example = {
  id: string,
  label: string,
  file: string,
  code: string,
  caption: option<string>,
  // The release that brought it, badged on its tab.
  newIn: option<string>,
}

let examples = [
  {
    id: "runs-once",
    label: "Runs once",
    file: "Stopwatch.res",
    code: stopwatchCode,
    caption: None,
    newIn: None,
  },
  {
    id: "computed",
    label: "Computed",
    file: "SplitBill.res",
    code: billCode,
    caption: None,
    newIn: None,
  },
  {
    id: "keyed-lists",
    label: "Keyed lists",
    file: "Leaderboard.res",
    code: leaderboardCode,
    caption: None,
    newIn: None,
  },
  {
    id: "async",
    label: "Async values",
    file: "WeatherCard.res",
    code: asyncCode,
    caption: Some("Experimental · live weather from Open-Meteo"),
    newIn: Some(NewBadge.next),
  },
]

module Examples = {
  type props = {}

  let make = (_props: props) => {
    let selected = Signal.make("runs-once")

    let tab = (example: example) =>
      View.element(
        "button",
        ~attrs=[
          View.attr("type", "button"),
          View.attr("role", "tab"),
          View.computedAttr("class", () =>
            Signal.get(selected) == example.id ? "examples-tab active" : "examples-tab"
          ),
          View.computedAttr("aria-selected", () =>
            Signal.get(selected) == example.id ? "true" : "false"
          ),
        ],
        ~events=[
          (
            "click",
            _ => {
              Signal.set(selected, example.id)
              PostHog.capture("home_example_selected", ~properties={"example": example.id})
            },
          ),
        ],
        ~children=switch example.newIn {
        | Some(version) => [
            View.text(example.label),
            <span class="examples-new"> {View.text("New in " ++ version)} </span>,
          ]
        | None => [View.text(example.label)]
        },
        (),
      )

    let current = Computed.make(() => {
      let id = Signal.get(selected)
      examples->Array.find(e => e.id == id)->Option.getOr(examples->Array.getUnsafe(0))
    })

    <section id="examples" class="home-section home-examples" ariaLabel="Examples">
      <div class="examples-panel">
        <div class="examples-tabs" role="tablist" ariaLabel="Examples">
          {View.fragment(examples->Array.map(tab))}
          <span class="examples-file"> {View.signalText(() => Signal.get(current).file)} </span>
        </div>
        <div class="examples-body">
          <div class="examples-code">
            {View.signalFragment(
              Computed.make(() => [
                <pre class="examples-pre"> {SyntaxHighlight.highlight(Signal.get(current).code)} </pre>,
              ]),
            )}
          </div>
          <div class="examples-demo">
            <div class="examples-stage">
              {View.signalFragment(
                Computed.make(() =>
                  switch Signal.get(selected) {
                  | "computed" => [<BillDemo />]
                  | "keyed-lists" => [<LeaderboardDemo />]
                  | "async" => [<AsyncDemo />]
                  | _ => [<StopwatchDemo />]
                  }
                ),
              )}
            </div>
            {View.signalFragment(
              Computed.make(() =>
                switch Signal.get(current).caption {
                | Some(caption) => [<p class="examples-caption"> {View.text(caption)} </p>]
                | None => []
                }
              ),
            )}
          </div>
        </div>
      </div>
    </section>
  }
}

// ---- How it works + why it matters, sharing one ring background ----

let coreSignalCode = `let count = Signal.make(0)`
let coreComputedCode = `let doubled = Computed.make(() =>
  Signal.get(count) * 2
)`
let coreEffectCode = `Effect.run(() => {
  Console.log(Signal.get(doubled))
  None
})`

module CoreItem = {
  type props = {
    role: string,
    name: string,
    description: string,
    code: string,
    icon: View.node,
    linked: bool,
  }

  let make = (props: props) => {
    <li class="core-item">
      <div class="core-row">
        {props.icon}
        {props.linked ? <span class="core-link" ariaHidden=true /> : View.fragment([])}
      </div>
      <span class="core-role"> {View.text(props.role)} </span>
      <h3 class="core-name"> {View.text(props.name)} </h3>
      <p> {View.text(props.description)} </p>
      <pre class="core-code"> {SyntaxHighlight.highlight(props.code)} </pre>
    </li>
  }
}

let coreIcon = children =>
  <svg class="core-node" width="64" height="64" viewBox="0 0 64 64" ariaHidden=true>
    <circle class="core-node-ring" cx="32" cy="32" r="30" />
    {children}
  </svg>

module HowItWorks = {
  type props = {}

  let make = (_props: props) => {
    <section class="home-pane" ariaLabel="How it works">
      <div class="home-pane-inner">
        <SectionHead
          label="How it works"
          title="Three building blocks."
          titleMuted="Everything in Xote starts here."
          body="Signals hold state, computed values derive from it, and effects carry changes out to the page. That’s everything you need before you build."
          link=("/docs/learn/signals", "Read the guide")
        />
        <ol class="core">
          <CoreItem
            role="01 · Source"
            name="Signal"
            description="Holds a value and tells whoever reads it when it changes."
            code=coreSignalCode
            linked=true
            icon={coreIcon(
              View.fragment([
                <circle class="core-signal-ring" cx="32" cy="32" r="19" />,
                <circle class="core-signal-dot" cx="32" cy="32" r="9" />,
              ]),
            )}
          />
          <CoreItem
            role="02 · Derived"
            name="Computed"
            description="Derives a value from other signals and keeps it current on its own."
            code=coreComputedCode
            linked=true
            icon={coreIcon(<circle class="core-shape" cx="32" cy="32" r="15" />)}
          />
          <CoreItem
            role="03 · Reaction"
            name="Effect"
            description="Runs whenever what it reads changes: update the page, save, log."
            code=coreEffectCode
            linked=false
            icon={coreIcon(<path class="core-shape" d="M32 17 L47 32 L32 47 L17 32 Z" />)}
          />
        </ol>
      </div>
    </section>
  }
}

// ---- Async values: the same blocks, for data that arrives later, on a lime pane ----

let loadValueCode = `let weather = Async.make(() =>
  Weather.get(Signal.get(city))
)`
let loadWaitCode = `<View.Suspense fallback={<Spinner />}>
  <Forecast weather />
</View.Suspense>`
let loadFailCode = `<View.ErrorBoundary
  fallback={(_, _) => {
    <Offline />
  }}
>
  <Forecast weather />
</View.ErrorBoundary>`

module AsyncValues = {
  type props = {}

  let make = (_props: props) => {
    <section class="home-pane home-pane-accent" ariaLabel="Async values">
      <div class="home-pane-inner">
        <SectionHead
          label="Async values"
          title="Data that arrives later."
          titleMuted="Read like any other signal."
          body="An async value is a signal whose value comes from a promise. Components read it with Signal.get, with no loading state to match on: Suspense covers the wait, an error boundary the failure. Experimental for now."
          link=("/docs/learn/async-values", "Read the guide")
        />
        <ol class="core">
          <CoreItem
            role="01 · Fetch"
            name="Async"
            description="A signal over a promise. It fetches again when what it reads changes, and only the latest answer lands."
            code=loadValueCode
            linked=true
            icon={coreIcon(
              View.fragment([
                <circle class="core-signal-ring core-dashed" cx="32" cy="32" r="19" />,
                <circle class="core-signal-dot" cx="32" cy="32" r="9" />,
              ]),
            )}
          />
          <CoreItem
            role="02 · Wait"
            name="Suspense"
            description="Shows a fallback until the first value arrives. Later fetches keep the last value on screen."
            code=loadWaitCode
            linked=true
            icon={coreIcon(<path class="core-shape" d="M21 17 H43 L32 32 L43 47 H21 L32 32 Z" />)}
          />
          <CoreItem
            role="03 · Fail"
            name="ErrorBoundary"
            description="A fetch that fails lands in the nearest boundary, which renders a fallback and can retry."
            code=loadFailCode
            linked=false
            icon={coreIcon(<path class="core-shape" d="M32 17 L48 45 H16 Z" />)}
          />
        </ol>
      </div>
    </section>
  }
}

type benefit = {title: string, body: string}

let benefits = [
  {title: "Fast by default", body: "No virtual DOM. Updates touch only the nodes that changed."},
  {title: "Sound types", body: "ReScript catches mistakes before they reach the browser."},
  {title: "Small surface", body: "Signal, Computed and Effect cover most of an app. The rest can wait."},
  {title: "Full stack", body: "Router, SSR and hydration when you need them."},
]

module WhyItMatters = {
  type props = {}

  let make = (_props: props) => {
    <section class="home-section" ariaLabel="Why it matters">
      <SectionHead
        label="Why it matters"
        title="Less to learn and hold."
        titleMuted="Less to break."
        body="A small API on top of a sound type system: fewer concepts to hold in your head, and fewer surprises once it ships."
      />
      <div class="benefits">
        {View.fragment(
          benefits->Array.map(b =>
            <div class="benefit">
              <h3> {View.text(b.title)} </h3>
              <p> {View.text(b.body)} </p>
            </div>
          ),
        )}
      </div>
    </section>
  }
}

// ---- Closing call to action ----
module GetStarted = {
  type props = {}

  let make = (_props: props) => {
    <section class="home-cta" ariaLabel="Get started">
      <div class="home-cta-inner">
        <div class="home-cta-copy">
          <h2>
            {View.text("Start with")}
            <br />
            {View.text("one signal.")}
          </h2>
          <p>
            {View.text("Install the package, add the JSX transform, and render your first component in a few minutes.")}
          </p>
        </div>
        <div class="home-cta-actions">
          {Router.link(
            ~to="/docs/quick-start",
            ~attrs=[View.attr("class", "btn-pill btn-ink btn-lg")],
            ~children=[View.text("Read the quick start →")],
            (),
          )}
          <InstallCopy />
        </div>
      </div>
    </section>
  }
}

type props = {}

let make = (_props: props) => {
  <Layout
    children={View.fragment([
      <Hero />,
      <Examples />,
      <div class="home-rings-area">
        <HowItWorks />
        <AsyncValues />
        <WhyItMatters />
      </div>,
      <GetStarted />,
    ])}
  />
}
