# Review 4b: static text that hydration miscounts (X4)

**Verdict: MAKE.** `View.null()`, or two static texts next to each other, makes hydration attach refs, handlers and signals to the wrong element. The fault is real, wider than reported, and blocking by the standard that decided X1. The fix is one `case` in `src/Hydration.res`.

Everything was run in a scratch copy, on Node and in Chromium 159. The repository's `src/` was not edited.

## The fault

`hydrateNodeWithWalker` steps over one DOM node for every `View.Text`. The browser does not make one node per text:

- `View.null()` is `text("")`, and empty text gets **no** node.
- `text("a")`, `text("b")` are joined into **one** node.

In both cases the walker gets ahead, and what follows is matched with a later node.

## 1. Reproduced

Each row is `<div>…<button ref onClick title=signal/>…</div>`, rendered on the server and hydrated. The results were the same in jsdom, in Chromium through `innerHTML`, and in Chromium in a parsed page.

| Children | Before | After |
|---|---|---|
| text, button (control) | Right | Right |
| **null**, button | No ref, click and signal lost, 1 warning | Right |
| `<i>`, **null**, button | The same | Right |
| button, **null** | Right | Right |
| **null**, button, `<u>` | Ref holds the `<u>`; click and signal lost, 1 warning | Right |
| **null**, button, `<u>`, text | Ref holds the `<u>`; click and signal lost, **no warning** | Right |
| `"a"`, `"b"`, button | No ref, click and signal lost, 1 warning | Right |
| `"a"`, null, `"b"`, button; null, `"a"`, button; `"a"`, null, button | The same | Right |
| a run that crosses a fragment | The same | Right |
| `"a"`, button, `"b"`, `"c"` | Right | Right |
| a component that returns null, then button | The same loss, 1 warning | Right |
| null before a component, a condition or a list | The button is lost, 1 or 2 warnings | Right |
| null before a reactive text | The button is lost **and the text never updates**, 2 warnings | Right |

So the report was wrong on one point: a warning is not certain. If enough nodes follow, there is none.

**In the app.** I put the `View.null()` form back in `TicketList.Search`, built it with each version of Xote, loaded the page and searched for "invoice":

| Loaded address | Before | After |
|---|---|---|
| `/tickets` (agent and customer) | Stays at `/tickets`, unfiltered, 3 warnings | `/tickets?q=invoice`, 1 row, no warning |
| `/tickets?status=open` | Stays there, 2 warnings | `/tickets?status=open&q=invoice`, 1 row, no warning |

## 2. Blocking: yes

There is a workaround, and the app uses it since `ca5b820`: leave the element out of an array. That argues against, so the case is a judgement. I find it blocking for the reasons that decided X1 in review 1c, and unlike X3:

- **The faulty form is the taught one.** `AGENTS.md` shows `else { View.null() }`, and `View.null()` is the documented way to render nothing. X3's workaround is the shape the documentation shows; here it is the opposite of it.
- **It depends on data.** The search worked when every filter was set, and failed when one was not.
- **It is far from its cause.** The element that breaks is a later sibling, possibly outside the component that returned null.
- **It passed everything.** The fault was in the complete app through reviews 3a to 3d and its browser tests, which collect console errors and not warnings. A newcomer found it by hand.
- **No check can cover it.** Whether a text is empty, or next to another, is known only at run time. The rule now in `fullstack/AGENTS.md` covers null only, not adjacent texts.

If the requester reads "blocking" as "the app cannot be finished", the answer is no: with its workaround, the app works today.

## 3. The change

Step over a node only if it is a text node:

```diff
--- a/src/Hydration.res
+++ b/src/Hydration.res
@@ -13,6 +13,7 @@
 
 module DOMWalker = {
   /* View types */
+  let textNode = 3
   let commentNode = 8
 
   /* Get node type */
@@ -150,9 +151,14 @@
 /* Hydrate a node by walking the server-rendered siblings of `walker` */
 let rec hydrateNodeWithWalker = (node: View.node, walker: DOMWalker.t): unit => {
   switch node {
-  | View.Text(_) => {
-      /* Skip text node in DOM */
+  | View.Text(_) =>
+    /* The browser makes no node for empty text, and one for texts next to each
+       other. The first text of a run steps over that node, if there is one, and
+       the rest find something else there and leave it. */
+    switch DOMWalker.peek(walker) {
+    | Some(node) if DOMWalker.nodeType(node) == DOMWalker.textNode =>
       let _ = DOMWalker.next(walker)
+    | _ => ()
     }
 
   | View.SignalText(signal) => {
```

**Why it is correct.** In parsed HTML a run of static texts gives no node or one, and never two in a row. Reactive texts, conditions, components and lists have comments around them, so they cannot join a run.

**Alternatives.**
- Skipping only `Text("")` is one line, but leaves adjacent texts broken.
- Writing a marker for each empty text changes the HTML of every server-rendered page, and also leaves adjacent texts broken.

### Test

It fails without the change ("empty first: the handler") and passes with it. It goes at the end of the suite in `tests/Hydration_test.res`:

```rescript
test("static text the browser leaves out or joins does not shift what follows", () => {
  /* No node for `""`, and one for texts next to each other: walking one node
     per text would land the ref and handler on the wrong node. */
  let empty = View.null
  let cases = [
    ("empty first", [empty()], [View.text("z")]),
    ("empty middle", [View.text("a"), empty(), View.text("b")], [empty()]),
    ("empties only", [empty(), empty()], []),
    ("adjacent", [View.text("a"), View.text("b")], []),
    ("after an element", [<i />, empty(), <i />, View.text("a"), View.text("b")], []),
  ]
  cases
  ->Array.map(
    ((name, before, after)) => {
      let clicks = ref(0)
      let field = View.Ref.make()
      let label = Signal.make("old")
      let component = () =>
        <div>
          {View.fragment(before)}
          <button ref=field onClick={_ => clicks := clicks.contents + 1}> {View.text("go")} </button>
          {empty()}
          {View.signalText(() => Signal.get(label))}
          {View.fragment(after)}
        </div>
      let {container} = Dom.render(SSR.renderToString(component))
      Hydration.hydrate(component, container)
      let button = Dom.Query.getByRole(container, "button")
      Dom.Event.click(button)
      Signal.set(label, "new")
      combineResults([
        assertEqual(clicks.contents, 1, ~message=`${name}: the handler`),
        assertTrue(View.Ref.peek(field)->Option.mapOr(false, el => el === button), ~message=`${name}: the ref`),
        assertTrue(
          Zekr__DomBindings.textContent(container)->String.includes("new"),
          ~message=`${name}: the reactive text`,
        ),
      ])
    },
  )
  ->combineResults
}),
```

### Suites

| | Before | After |
|---|---|---|
| Synchronous | 264 of 264 | 265 of 265 (one is new) |
| Asynchronous | 76 of 77 | 76 of 77, the same known failure |
| JSX runtime, dev mode, exports, package boundary | Pass | Pass |
| `fullstack`: `npm test`, with browser tests | Not run | All passed |

## Cost and side effects

- **People who only use the UI library:** none. `dist/xote.mjs`, `client`, `router` and `ssr` are byte for byte the same. Only `dist/hydration.mjs` grows, from 5068 to 5161 bytes (24 after gzip).
- **People who hydrate:** one `nodeType` read per static text. The HTML does not change.
- **Behaviour that changes:** elements that were dead after hydration now work, so handlers and `ref`s that never ran will run.
- **Markup that does not match the view:** if a static text has no text node where one is expected, hydration now stays where it is instead of eating the next node. That is the better guess.
- **Not fixed:** a keyed row that renders to nothing is still not adopted (part of X3). It does warn.

## If it is made

- Its own `fix:` commit, with the test.
- Run `npm install` in `fullstack/`, which holds a packed copy of Xote.
- Remove the `View.null()` rule from `fullstack/AGENTS.md` and the comment in `TicketList.Search`. The array can stay.
- Add X4 to "Changes to Xote" in `fullstack.md`, and correct "Only X1 is made" and "One correction".
- Worth considering: let the browser tests fail on `[Xote Hydration]` warnings too. That would have caught this one.

## Not verified

Browsers other than Chromium. Pages that arrive in several network chunks. `docs-website` was not built with the change.
