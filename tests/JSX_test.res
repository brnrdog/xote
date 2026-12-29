open! Zekr

%%raw(`
function __xoteTestDispatchEventByName(node, eventName) {
  node.dispatchEvent(new Event(eventName, {bubbles: true}));
}
`)

let mountTo = (node, container) => {
  LegacyTestDom.mount(node, container)
  container
}

@get external valueOf: 'a => string = "value"
@get external selectedIndexOf: 'a => int = "selectedIndex"
@send external querySelector: ('a, string) => Nullable.t<'b> = "querySelector"
@val external objectIs: ('a, 'a) => bool = "Object.is"
@val external dispatchEventByName: ('a, string) => unit = "__xoteTestDispatchEventByName"

/* Live subscriber links of a signal — the leak this guards against is
   invisible from the DOM. */
let subscriberCount: Signal.t<'a> => int = %raw(`function (signal) {
  let count = 0
  let link = signal.subs.first
  while (link) { count = count + 1; link = link.nextSub }
  return count
}`)

type keyedForItem = {id: string, label: string}

let suite = Zekr.suite(
  "JSX",
  [
    test("renders basic JSX element with class", () => {
      let {container} = Dom.render("")
      let _ = mountTo(<div class="container"> {View.text("Hello JSX")} </div>, container)
      let el = Dom.Query.getByText(container, "Hello JSX")
      combineResults([Dom.Assert.toBeInTheDocument(el), Dom.Assert.toHaveClass(el, "container")])
    }),
    test("handles click events in JSX", () => {
      let {container} = Dom.render("")
      let clicked = ref(false)
      let _ = mountTo(
        <button onClick={_evt => clicked := true}> {View.text("Press")} </button>,
        container,
      )
      let btn = Dom.Query.getByRole(container, "button")
      Dom.Event.click(btn)
      assertTrue(clicked.contents)
    }),
    test("handles pointer events in JSX", () => {
      let {container} = Dom.render("")
      let pointerDown = ref(false)
      let pointerUp = ref(false)
      let _ = mountTo(
        <button
          onPointerDown={_evt => pointerDown := true}
          onPointerUp={_evt => pointerUp := true}>
          {View.text("Drag handle")}
        </button>,
        container,
      )
      let btn = Dom.Query.getByRole(container, "button")

      dispatchEventByName(btn, "pointerdown")
      dispatchEventByName(btn, "pointerup")

      combineResults([
        assertTrue(pointerDown.contents),
        assertTrue(pointerUp.contents),
      ])
    }),
    test("renders input with type and placeholder", () => {
      let {container} = Dom.render("")
      let _ = mountTo(<input type_="text" placeholder="Enter name" />, container)
      let input = Dom.Query.getByPlaceholder(container, "Enter name")
      Dom.Assert.toHaveAttribute(input, "type", ~value="text")
    }),
    test("renders multiple children in JSX", () => {
      let {container} = Dom.render("")
      let _ = mountTo(
        <ul>
          <li> {View.text("One")} </li>
          <li> {View.text("Two")} </li>
          <li> {View.text("Three")} </li>
        </ul>,
        container,
      )
      let items = Dom.Query.getAllByRole(container, "listitem")
      assertEqual(Array.length(items), 3)
    }),
    test("View.For renders static data", () => {
      let {container} = Dom.render("")
      let _ = mountTo(
        <ul>
          <View.For
            each={MaybeSignal.static(["One", "Two"])}
            render={label => <li> {View.text(label)} </li>}
          />
        </ul>,
        container,
      )
      assertEqual(
        Dom.Query.getAllByRole(container, "listitem")->Array.map(Zekr__DomBindings.textContent),
        ["One", "Two"],
      )
    }),
    test("View.For renders reactive data", () => {
      let {container} = Dom.render("")
      let items = Signal.make(["One"])
      let _ = mountTo(
        <ul>
          <View.For
            each={MaybeSignal.reactive(items)}
            render={label => <li> {View.text(label)} </li>}
          />
        </ul>,
        container,
      )

      let r1 = assertEqual(
        Dom.Query.getAllByRole(container, "listitem")->Array.map(Zekr__DomBindings.textContent),
        ["One"],
      )
      Signal.set(items, ["Two", "Three"])
      let r2 = assertEqual(
        Dom.Query.getAllByRole(container, "listitem")->Array.map(Zekr__DomBindings.textContent),
        ["Two", "Three"],
      )

      combineResults([r1, r2])
    }),
    test("View.Show renders conditional branches", () => {
      let {container} = Dom.render("")
      let visible = Signal.make(false)
      let _ = mountTo(
        <View.Show when_={MaybeSignal.reactive(visible)} fallback={<p> {View.text("Hidden")} </p>}>
          <p> {View.text("Visible")} </p>
        </View.Show>,
        container,
      )

      let r1 = Dom.Assert.toHaveTextContent(container, "Hidden")
      Signal.set(visible, true)
      let r2 = Dom.Assert.toHaveTextContent(container, "Visible")
      Signal.set(visible, false)
      let r3 = Dom.Assert.toHaveTextContent(container, "Hidden")

      combineResults([r1, r2, r3])
    }),
    test("View.Maybe renders option values and fallback", () => {
      let {container} = Dom.render("")
      let selected = Signal.make(None)
      let _ = mountTo(
        <View.Maybe
          value={MaybeSignal.reactive(selected)}
          fallback={<p> {View.text("None")} </p>}
          render={value => <p> {View.text("Selected: " ++ value)} </p>}
        />,
        container,
      )

      let r1 = Dom.Assert.toHaveTextContent(container, "None")
      Signal.set(selected, Some("Ada"))
      let r2 = Dom.Assert.toHaveTextContent(container, "Selected: Ada")
      Signal.set(selected, None)
      let r3 = Dom.Assert.toHaveTextContent(container, "None")

      combineResults([r1, r2, r3])
    }),
    test("View.Value renders reactive values", () => {
      let {container} = Dom.render("")
      let count = Signal.make(1)
      let _ = mountTo(
        <View.Value
          value={MaybeSignal.reactive(count)}
          render={value => <p> {View.text("Count: " ++ value->Int.toString)} </p>}
        />,
        container,
      )

      let r1 = Dom.Assert.toHaveTextContent(container, "Count: 1")
      Signal.set(count, 2)
      let r2 = Dom.Assert.toHaveTextContent(container, "Count: 2")

      combineResults([r1, r2])
    }),
    test("View.render flattens a fragment result into the reactive pass", () => {
      let visible = Signal.make(true)
      let node = View.render(
        MaybeSignal.reactive(visible),
        _ => View.fragment([View.text("a"), View.text("b")]),
      )

      /* Keyed reconciliation only engages when *every* child of a reactive pass
       is `Keyed`, so a wrapper fragment here would silently disable it for the
       multi-child callers (`Show`, `Maybe`). */
      let childCount = switch node {
      | View.SignalFragment(signal) => Signal.get(signal)->Array.length
      | _ => -1
      }

      assertEqual(childCount, 2)
    }),
    test("View.Maybe keeps keyed DOM identity when the value is replaced by an equal one", () => {
      let {container} = Dom.render("")
      /* (id, label): the row is re-fetched, so the value changes identity while
       the key and the rendered props stay equal. */
      let selected = Signal.make(Some(("row-1", "Apple")))
      let _ = mountTo(
        <ul>
          <View.Maybe
            value={MaybeSignal.reactive(selected)}
            render={((id, _label)) => <li key={id} id={id} />}
          />
        </ul>,
        container,
      )

      let before = Dom.Query.getAllByRole(container, "listitem")->Array.get(0)->Option.getUnsafe
      /* The keyed path reuses the element; clear-and-rebuild replaces it. */
      Signal.set(selected, Some(("row-1", "Apricot")))
      let after = Dom.Query.getAllByRole(container, "listitem")->Array.get(0)->Option.getUnsafe

      assertTrue(before === after)
    }),
    test("View.render disposes its computed when the component unmounts", () => {
      let {container} = Dom.render("")
      let mounted = Signal.make(true)
      let source = Signal.make(1)
      let renders = ref(0)
      let captured = ref(None)

      let child = () => {
        let node = View.render(
          MaybeSignal.reactive(source),
          value => {
            renders := renders.contents + 1
            View.text(value->Int.toString)
          },
        )

        switch node {
        | View.SignalFragment(signal) => captured := Some(signal)
        | _ => ()
        }

        <div> node </div>
      }

      let _ = mountTo(
        <View.Show when_={MaybeSignal.reactive(mounted)}> {View.LazyComponent(child)} </View.Show>,
        container,
      )

      let whileMounted = renders.contents
      Signal.set(mounted, false)
      let subscribed = subscriberCount(source)
      Signal.set(source, 2)
      /* A live computed would still be linked to `source` and be recomputed by
       the fragment's effect on the write; one disposed with its owner is
       unlinked, and nothing re-renders. (Reading the disposed computed by hand
       is allowed to recompute it — upstream keeps a disposed computed usable —
       so that is not what is asserted here.) */
      combineResults([
        assertEqual(whileMounted, 1),
        assertEqual(subscribed, 0),
        assertEqual(renders.contents, 1),
        assertTrue(captured.contents->Option.isSome),
      ])
    }),
    test("View value primitives render static values", () => {
      let {container} = Dom.render("")
      let _ = mountTo(
        <p>
          <View.Text value={MaybeSignal.static("Items: ")} />
          <View.Int value={MaybeSignal.static(2)} />
          <View.Text value={MaybeSignal.static(", ratio: ")} />
          <View.Float value={MaybeSignal.static(1.5)} />
          <View.Text value={MaybeSignal.static(", ready: ")} />
          <View.Bool value={MaybeSignal.static(true)} />
        </p>,
        container,
      )

      Dom.Assert.toHaveTextContent(container, "Items: 2, ratio: 1.5, ready: true")
    }),
    test("View value primitives render reactive values", () => {
      let {container} = Dom.render("")
      let label = Signal.make("Count: ")
      let count = Signal.make(1)
      let ready = Signal.make(false)
      let _ = mountTo(
        <p>
          <View.Text value={MaybeSignal.reactive(label)} />
          <View.Int value={MaybeSignal.reactive(count)} />
          <View.Text value={MaybeSignal.static(", ready: ")} />
          <View.Bool value={MaybeSignal.reactive(ready)} />
        </p>,
        container,
      )

      let r1 = Dom.Assert.toHaveTextContent(container, "Count: 1, ready: false")
      Signal.set(label, "Total: ")
      Signal.set(count, 2)
      Signal.set(ready, true)
      let r2 = Dom.Assert.toHaveTextContent(container, "Total: 2, ready: true")

      combineResults([r1, r2])
    }),
    test("View value primitives render child values", () => {
      let {container} = Dom.render("")
      let _ = mountTo(
        <p>
          <View.Text> "Items: " </View.Text>
          <View.Int> {2} </View.Int>
          <View.Text> ", ratio: " </View.Text>
          <View.Float> {1.5} </View.Float>
          <View.Text> ", ready: " </View.Text>
          <View.Bool> {true} </View.Bool>
        </p>,
        container,
      )

      Dom.Assert.toHaveTextContent(container, "Items: 2, ratio: 1.5, ready: true")
    }),
    test("View value primitives render signal children", () => {
      let {container} = Dom.render("")
      let label = Signal.make("Count: ")
      let count = Signal.make(1)
      let ready = Signal.make(false)
      let _ = mountTo(
        <p>
          <View.Text> {label} </View.Text>
          <View.Int> {count} </View.Int>
          <View.Text> ", ready: " </View.Text>
          <View.Bool> {ready} </View.Bool>
        </p>,
        container,
      )

      let r1 = Dom.Assert.toHaveTextContent(container, "Count: 1, ready: false")
      Signal.set(label, "Total: ")
      Signal.set(count, 2)
      Signal.set(ready, true)
      let r2 = Dom.Assert.toHaveTextContent(container, "Total: 2, ready: true")

      combineResults([r1, r2])
    }),
    test("View value primitives render MaybeSignal children", () => {
      let {container} = Dom.render("")
      let count = Signal.make(1)
      let label: MaybeSignal.t<string> = MaybeSignal.static("Count: ")
      let value: MaybeSignal.t<int> = MaybeSignal.reactive(count)
      let _ = mountTo(
        <p>
          <View.Text> {label} </View.Text>
          <View.Int> {value} </View.Int>
        </p>,
        container,
      )

      let r1 = Dom.Assert.toHaveTextContent(container, "Count: 1")
      Signal.set(count, 2)
      let r2 = Dom.Assert.toHaveTextContent(container, "Count: 2")

      combineResults([r1, r2])
    }),
    test("View value primitives tolerate empty props", () => {
      let {container} = Dom.render("")
      let _ = mountTo(
        <p>
          <View.Text />
          <View.Int />
          <View.Float />
          <View.Bool />
        </p>,
        container,
      )

      Dom.Assert.toHaveTextContent(container, "")
    }),
    test("View value primitives treat null and undefined as empty output", () => {
      let {container} = Dom.render("")
      let nullText: string = %raw("null")
      let undefinedText: string = %raw("undefined")
      let nullInt: int = %raw("null")
      let undefinedInt: int = %raw("undefined")
      let nullFloat: float = %raw("null")
      let undefinedFloat: float = %raw("undefined")
      let nullBool: bool = %raw("null")
      let undefinedBool: bool = %raw("undefined")

      let _ = mountTo(
        <p>
          <View.Text value={nullText} />
          <View.Text value={undefinedText} />
          <View.Int value={nullInt} />
          <View.Int value={undefinedInt} />
          <View.Float value={nullFloat} />
          <View.Float value={undefinedFloat} />
          <View.Bool value={nullBool} />
          <View.Bool value={undefinedBool} />
        </p>,
        container,
      )

      Dom.Assert.toHaveTextContent(container, "")
    }),
    test("View.Text renders formatted MaybeSignal children", () => {
      let {container} = Dom.render("")
      let nameSignal = Signal.make("Ada")
      let reactiveName: MaybeSignal.t<string> = MaybeSignal.reactive(nameSignal)
      let _ = mountTo(
        <p>
          <View.Text> {() => `Hello, ${MaybeSignal.get(reactiveName)}`} </View.Text>
        </p>,
        container,
      )

      let r1 = Dom.Assert.toHaveTextContent(container, "Hello, Ada")
      Signal.set(nameSignal, "Grace")
      let r2 = Dom.Assert.toHaveTextContent(container, "Hello, Grace")

      combineResults([r1, r2])
    }),
    test("View.Value detaches previous reactive descendants after shape changes", () => {
      let {container} = Dom.render("")
      let selected = Signal.make(true)
      let first = Signal.make("First")
      let second = Signal.make("Second")

      let _ = mountTo(
        <View.Value
          value={MaybeSignal.reactive(selected)}
          render={isFirst =>
            if isFirst {
              <p> <View.Text> {first} </View.Text> </p>
            } else {
              <section> <View.Text> {second} </View.Text> </section>
            }}
        />,
        container,
      )

      let r1 = Dom.Assert.toHaveTextContent(container, "First")
      Signal.set(selected, false)
      let r2 = Dom.Assert.toHaveTextContent(container, "Second")
      Signal.set(first, "Detached")
      let r3 = Dom.Assert.toHaveTextContent(container, "Second")
      Signal.set(second, "Current")
      let r4 = Dom.Assert.toHaveTextContent(container, "Current")

      combineResults([r1, r2, r3, r4])
    }),
    test("renders JSX with reactive class via MaybeSignal", () => {
      let {container} = Dom.render("")
      let cls = Signal.make("initial")
      let _ = mountTo(
        <div class={MaybeSignal.reactive(cls)}> {View.text("reactive")} </div>,
        container,
      )
      let el = Dom.Query.getByText(container, "reactive")
      let r1 = Dom.Assert.toHaveClass(el, "initial")
      Signal.set(cls, "updated")
      let r2 = Dom.Assert.toHaveClass(el, "updated")
      combineResults([r1, r2])
    }),
    test("controlled select honors the initial reactive value", () => {
      let {container} = Dom.render("")
      let selected = Signal.make("green")

      let _ = mountTo(
        <select value={MaybeSignal.reactive(selected)}>
          <option value="red"> {View.text("Red")} </option>
          <option value="green"> {View.text("Green")} </option>
        </select>,
        container,
      )

      switch querySelector(container, "select")->Nullable.toOption {
      | Some(select) =>
          combineResults([
            assertEqual(valueOf(select), "green"),
            assertEqual(selectedIndexOf(select), 1),
          ])
      | None => assertTrue(false)
      }
    }),
    test("renders SVG element with SVG-specific attributes via JSX", () => {
      let {container} = Dom.render("")
      let _ = mountTo(
        <svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 100 100" width="100" height="100">
          <circle cx="50" cy="50" r="40" fill="red" stroke="black" strokeWidth="2" />
          <path d="M10 10 L90 90" stroke="blue" fill="none" strokeLinecap="round" />
        </svg>,
        container,
      )

      switch querySelector(container, "svg")->Nullable.toOption {
      | Some(svg) =>
        switch (
          querySelector(svg, "circle")->Nullable.toOption,
          querySelector(svg, "path")->Nullable.toOption,
        ) {
        | (Some(circle), Some(path)) =>
          combineResults([
            Dom.Assert.toHaveAttribute(svg, "viewBox", ~value="0 0 100 100"),
            Dom.Assert.toHaveAttribute(circle, "cx", ~value="50"),
            Dom.Assert.toHaveAttribute(circle, "cy", ~value="50"),
            Dom.Assert.toHaveAttribute(circle, "r", ~value="40"),
            Dom.Assert.toHaveAttribute(circle, "fill", ~value="red"),
            Dom.Assert.toHaveAttribute(circle, "stroke", ~value="black"),
            Dom.Assert.toHaveAttribute(circle, "stroke-width", ~value="2"),
            Dom.Assert.toHaveAttribute(path, "d", ~value="M10 10 L90 90"),
            Dom.Assert.toHaveAttribute(path, "stroke-linecap", ~value="round"),
          ])
        | _ => assertTrue(false)
        }
      | None => assertTrue(false)
      }
    }),
    test("renders SVG element with reactive fill attribute", () => {
      let {container} = Dom.render("")
      let color = Signal.make("red")
      let _ = mountTo(
        <svg viewBox="0 0 10 10">
          <rect x="0" y="0" width="10" height="10" fill={MaybeSignal.reactive(color)} />
        </svg>,
        container,
      )

      switch querySelector(container, "rect")->Nullable.toOption {
      | Some(rect) =>
        let r1 = Dom.Assert.toHaveAttribute(rect, "fill", ~value="red")
        Signal.set(color, "blue")
        let r2 = Dom.Assert.toHaveAttribute(rect, "fill", ~value="blue")
        combineResults([r1, r2])
      | None => assertTrue(false)
      }
    }),
    test("renders disabled input via JSX boolean attribute", () => {
      let {container} = Dom.render("")
      let _ = mountTo(
        <input type_="text" disabled={true} placeholder="disabled field" />,
        container,
      )
      let input = Dom.Query.getByPlaceholder(container, "disabled field")
      Dom.Assert.toBeDisabled(input)
    }),
    test("renders JSX heading elements with correct roles", () => {
      let {container} = Dom.render("")
      let _ = mountTo(
        <div>
          <h1> {View.text("Title")} </h1>
          <h2> {View.text("Subtitle")} </h2>
        </div>,
        container,
      )
      combineResults([
        Dom.Assert.toBeInTheDocument(Dom.Query.getByRole(container, "heading", ~level=1)),
        Dom.Assert.toBeInTheDocument(Dom.Query.getByRole(container, "heading", ~level=2)),
      ])
    }),
    test("renders link with href", () => {
      let {container} = Dom.render("")
      let _ = mountTo(<a href="/about"> {View.text("About")} </a>, container)
      let link = Dom.Query.getByRole(container, "link")
      Dom.Assert.toHaveAttribute(link, "href", ~value="/about")
    }),
    test("renders image with src and alt", () => {
      let {container} = Dom.render("")
      let _ = mountTo(<img src="/logo.png" alt="Logo" />, container)
      let img = Dom.Query.getByAltText(container, "Logo")
      Dom.Assert.toHaveAttribute(img, "src", ~value="/logo.png")
    }),
    test("component with effect inside computed does not leak dependencies", () => {
      // This test reproduces the timer example bug: when a JSX component
      // containing Effect.run is rendered inside a Computed.make (e.g. via
      // signalFragment for tab switching), the effect's Signal.get calls
      // must be tracked by the effect itself, not by the outer computed.
      let {container} = Dom.render("")

      module EffectComponent = {
        type props = {}
        let make = (_props: props) => {
          let counter = Signal.make(0)

          Effect.run(
            () => {
              let _ = Signal.get(counter)
              None
            },
          )

          <div>
            <span> {View.signalInt(() => Signal.get(counter))} </span>
            <button onClick={_evt => Signal.update(counter, n => n + 1)}>
              {View.text("Inc")}
            </button>
          </div>
        }
      }

      let tab = Signal.make("other")

      let _ = mountTo(
        View.signalFragment(
          Computed.make(
            () =>
              switch Signal.get(tab) {
              | "effect" => [<EffectComponent />]
              | _ => [View.text("other tab")]
              },
          ),
        ),
        container,
      )

      // Switch to the component with an effect
      Signal.set(tab, "effect")
      let r1 = Dom.Assert.toHaveTextContent(container, "0Inc")

      // Click the button - this should update the counter without
      // recreating the component (i.e. the outer computed should NOT re-run)
      let btn = Dom.Query.getByRole(container, "button")
      Dom.Event.click(btn)
      let r2 = Dom.Assert.toHaveTextContent(container, "1Inc")

      Dom.Event.click(btn)
      let r3 = Dom.Assert.toHaveTextContent(container, "2Inc")

      combineResults([r1, r2, r3])
    }),
    test("jsx keyed components reconcile by key inside signal fragments", () => {
      module Row = {
        type item = {id: string, label: string}
        type props = {item: item}

        let make = (props: props) => {
          <li> {View.text(props.item.label)} </li>
        }
      }

      let {container} = Dom.render("")
      let apple: Row.item = {id: "1", label: "Apple"}
      let banana: Row.item = {id: "2", label: "Banana"}
      let items = Signal.make([apple, banana])

      let _ = mountTo(
        <ul>
          {View.signalFragment(
            Computed.make(() =>
              Signal.get(items)->Array.map(item => <Row key={item.id} item={item} />)
            ),
          )}
        </ul>,
        container,
      )

      let initialNodes = Dom.Query.getAllByRole(container, "listitem")
      let appleNode = initialNodes->Array.get(0)->Option.getUnsafe
      let bananaNode = initialNodes->Array.get(1)->Option.getUnsafe

      Signal.set(items, [banana, apple])

      let reorderedNodes = Dom.Query.getAllByRole(container, "listitem")
      let reorderedBanana = reorderedNodes->Array.get(0)->Option.getUnsafe
      let reorderedApple = reorderedNodes->Array.get(1)->Option.getUnsafe

      let updatedBanana: Row.item = {id: "2", label: "Blueberry"}
      Signal.set(items, [updatedBanana, apple])

      let updatedNodes = Dom.Query.getAllByRole(container, "listitem")
      let updatedFirst = updatedNodes->Array.get(0)->Option.getUnsafe
      let updatedSecond = updatedNodes->Array.get(1)->Option.getUnsafe

      combineResults([
        assertEqual(
          reorderedNodes->Array.map(Zekr__DomBindings.textContent),
          ["Banana", "Apple"],
        ),
        assertTrue(objectIs(reorderedBanana, bananaNode)),
        assertTrue(objectIs(reorderedApple, appleNode)),
        assertEqual(
          updatedNodes->Array.map(Zekr__DomBindings.textContent),
          ["Blueberry", "Apple"],
        ),
        assertFalse(objectIs(updatedFirst, bananaNode)),
        assertTrue(objectIs(updatedSecond, appleNode)),
      ])
    }),
    test("View.For reconciles reactive data when by is provided", () => {
      let {container} = Dom.render("")
      let apple: keyedForItem = {id: "1", label: "Apple"}
      let banana: keyedForItem = {id: "2", label: "Banana"}
      let items = Signal.make([apple, banana])

      let _ = mountTo(
        <ul>
          <View.For
            each={MaybeSignal.reactive(items)}
            by={item => item.id}
            render={item => <li> {View.text(item.label)} </li>}
          />
        </ul>,
        container,
      )

      let initialNodes = Dom.Query.getAllByRole(container, "listitem")
      let appleNode = initialNodes->Array.get(0)->Option.getUnsafe
      let bananaNode = initialNodes->Array.get(1)->Option.getUnsafe

      Signal.set(items, [banana, apple])

      let reorderedNodes = Dom.Query.getAllByRole(container, "listitem")
      let reorderedBanana = reorderedNodes->Array.get(0)->Option.getUnsafe
      let reorderedApple = reorderedNodes->Array.get(1)->Option.getUnsafe

      combineResults([
        assertEqual(
          reorderedNodes->Array.map(Zekr__DomBindings.textContent),
          ["Banana", "Apple"],
        ),
        assertTrue(objectIs(reorderedBanana, bananaNode)),
        assertTrue(objectIs(reorderedApple, appleNode)),
      ])
    }),
    test("View.KeyedFor renders static data", () => {
      let {container} = Dom.render("")
      let apple: keyedForItem = {id: "1", label: "Apple"}
      let banana: keyedForItem = {id: "2", label: "Banana"}

      let _ = mountTo(
        <ul>
          <View.KeyedFor
            each={MaybeSignal.static([apple, banana])}
            by={item => item.id}
            render={item => <li> {View.text(item.label)} </li>}
          />
        </ul>,
        container,
      )

      assertEqual(
        Dom.Query.getAllByRole(container, "listitem")->Array.map(Zekr__DomBindings.textContent),
        ["Apple", "Banana"],
      )
    }),
    test("View.KeyedFor reconciles reactive data", () => {
      let {container} = Dom.render("")
      let apple: keyedForItem = {id: "1", label: "Apple"}
      let banana: keyedForItem = {id: "2", label: "Banana"}
      let cherry: keyedForItem = {id: "3", label: "Cherry"}
      let items = Signal.make([apple, banana])

      let _ = mountTo(
        <ul>
          <View.KeyedFor
            each={MaybeSignal.reactive(items)}
            by={item => item.id}
            render={item => <li> {View.text(item.label)} </li>}
          />
        </ul>,
        container,
      )

      let initialNodes = Dom.Query.getAllByRole(container, "listitem")
      let appleNode = initialNodes->Array.get(0)->Option.getUnsafe
      let bananaNode = initialNodes->Array.get(1)->Option.getUnsafe

      Signal.set(items, [cherry, banana, apple])

      let updatedNodes = Dom.Query.getAllByRole(container, "listitem")
      let updatedCherry = updatedNodes->Array.get(0)->Option.getUnsafe
      let updatedBanana = updatedNodes->Array.get(1)->Option.getUnsafe
      let updatedApple = updatedNodes->Array.get(2)->Option.getUnsafe

      combineResults([
        assertEqual(
          updatedNodes->Array.map(Zekr__DomBindings.textContent),
          ["Cherry", "Banana", "Apple"],
        ),
        assertFalse(objectIs(updatedCherry, appleNode)),
        assertFalse(objectIs(updatedCherry, bananaNode)),
        assertTrue(objectIs(updatedBanana, bananaNode)),
        assertTrue(objectIs(updatedApple, appleNode)),
      ])
    }),
    test("attrs escape hatch renders attributes without a typed prop", () => {
      let {container} = Dom.render("")
      let _ = mountTo(
        <div
          role="tablist"
          attrs=[("aria-controls", "panel-1"), ("aria-orientation", "horizontal")]>
          {View.text("Tabs")}
        </div>,
        container,
      )
      let el = Dom.Query.getByRole(container, "tablist")
      combineResults([
        Dom.Assert.toHaveAttribute(el, "aria-controls", ~value="panel-1"),
        Dom.Assert.toHaveAttribute(el, "aria-orientation", ~value="horizontal"),
      ])
    }),
    test("attrs escape hatch accepts View attribute values", () => {
      let {container} = Dom.render("")
      let level = Signal.make("50")
      let _ = mountTo(
        <div
          role="slider"
          attrs=[
            View.attr("aria-valuemin", "0"),
            View.attr("aria-valuemax", "100"),
            View.signalAttr("aria-valuenow", level),
          ]>
          {View.text("Volume")}
        </div>,
        container,
      )
      let el = Dom.Query.getByRole(container, "slider")
      let r1 = Dom.Assert.toHaveAttribute(el, "aria-valuenow", ~value="50")
      Signal.set(level, "80")
      combineResults([
        r1,
        Dom.Assert.toHaveAttribute(el, "aria-valuemin", ~value="0"),
        Dom.Assert.toHaveAttribute(el, "aria-valuenow", ~value="80"),
      ])
    }),
    test("attrs escape hatch overrides a typed prop with the same key", () => {
      let {container} = Dom.render("")
      let _ = mountTo(
        <div class="from-prop" attrs=[("class", "from-attrs")]> {View.text("Box")} </div>,
        container,
      )
      let el = Dom.Query.getByText(container, "Box")
      combineResults([
        Dom.Assert.toHaveClass(el, "from-attrs"),
        Dom.Assert.toNotHaveClass(el, "from-prop"),
        /* The typed prop is dropped rather than rendered twice */
        assertEqual(
          SSR.renderToString(() =>
            <div class="from-prop" attrs=[("class", "from-attrs")]> {View.text("Box")} </div>
          ),
          `<div class="from-attrs">Box</div>`,
        ),
      ])
    }),
    test("attrs escape hatch toggles presence-based state attributes", () => {
      let {container} = Dom.render("")
      let checked = Signal.make(false)
      let _ = mountTo(
        <button
          role="switch"
          attrs=[
            View.optionalComputedAttr("data-checked", () => Signal.get(checked) ? Some("") : None),
            View.optionalComputedAttr("aria-checked", () =>
              Some(Signal.get(checked) ? "true" : "false")
            ),
          ]>
          {View.text("Toggle")}
        </button>,
        container,
      )
      let el = Dom.Query.getByRole(container, "switch")
      let r1 = Dom.Assert.toNotHaveAttribute(el, "data-checked")
      let r2 = Dom.Assert.toHaveAttribute(el, "aria-checked", ~value="false")
      Signal.set(checked, true)
      combineResults([
        r1,
        r2,
        Dom.Assert.toHaveAttribute(el, "data-checked", ~value=""),
        Dom.Assert.toHaveAttribute(el, "aria-checked", ~value="true"),
      ])
    }),
    test("a thunk returning None removes the attribute", () => {
      let {container} = Dom.render("")
      let open_ = Signal.make(true)
      let _ = mountTo(
        <div attrs=[("data-open", () => Signal.get(open_) ? Some("") : None)]>
          {View.text("Panel")}
        </div>,
        container,
      )
      let el = Dom.Query.getByText(container, "Panel")
      let r1 = Dom.Assert.toHaveAttribute(el, "data-open", ~value="")
      Signal.set(open_, false)
      combineResults([r1, Dom.Assert.toNotHaveAttribute(el, "data-open")])
    }),
    test("aria state props keep their true/false value", () => {
      let {container} = Dom.render("")
      let _ = mountTo(
        <button ariaExpanded={false} ariaSelected={true}> {View.text("Menu")} </button>,
        container,
      )
      let el = Dom.Query.getByRole(container, "button")
      combineResults([
        Dom.Assert.toHaveAttribute(el, "aria-expanded", ~value="false"),
        Dom.Assert.toHaveAttribute(el, "aria-selected", ~value="true"),
      ])
    }),
  ],
  ~afterEach=() => Dom.cleanup(),
)
