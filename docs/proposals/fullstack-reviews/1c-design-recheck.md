# Review 1c: the revised design, and the three proposed changes to Xote

Reviewed: `docs/proposals/fullstack.md` and `fullstack-decisions.md` at `f936c63`, against the findings of 1a and 1b, and the combined diff for X1 to X3.

**Method.** Copies of the repository in a scratch directory: untouched, X1 alone, and all three. In each: `npx rescript`, the synchronous and asynchronous suites. In the untouched and combined copies also the JSX runtime, development mode, export and package boundary tests. Bugs were reproduced with my own scripts, which render each tree both mounted and hydrated in jsdom. X1 and X3 were also run in Chromium. The kit does not exist yet, so Design C was read, and only its two riskiest mechanisms were run, on bare signals. The scripts are not kept.

## Verdict

Design C can be built after two short corrections to its text, N1 and N2. All blocking findings of 1a and 1b have a real answer in the design text or its code, with one exception: the answer to 1a-6 and 1b-B2 was X2, which is refused below, so N2 has to take its place.

| Change | Is the bug real? | Blocking here? | Is the fix correct and smallest? | Verdict |
|---|---|---|---|---|
| X1 | Yes | **Yes** | Yes | **MAKE** |
| X2 | Yes | No | Matches the documentation, but changes output silently | **DO NOT MAKE** in this work |
| X3 | Yes | No | Yes, as far as tried | **DO NOT MAKE** in this work |

## Job 1: the earlier blocking findings

| Finding | Resolved? | Evidence |
|---|---|---|
| 1a-1, 1b-B4 push destroys DOM | Yes, as design | "A push changes only what changed" keeps old objects down to array items. The remaining trap is admitted. Focus in a real page is listed as unproven |
| 1a-2 hydration rebuilds the screen | Yes | Run: one-row keyed list over a seeded `Async`. The server's `<input>` is the same node afterwards, with 0 fetches. The old screen stays during a load, and a late `/b` does not replace `/c` |
| 1a-3 command skips the read rule | Yes | First case of `decide`; it covers all four actions, `OpenNew` included |
| 1a-4 outcomes without a place | Yes | `Action.state` and `problem` cover each outcome 1a listed, `onDone` covers success |
| 1a-5 viewer over time | Yes | The stamp is worked out again on every push, and the routes for sign-in and sign-out call `changed` |
| 1a-6, 1b-B2 effects outlive a request | **Only through X2** | See N2 |
| 1b-B1 empty condition | Through X1 | Approved below |
| 1b-B3 `select` tears | Yes, for a page | Run: selects written before `data` in one batch. A text leaf, an attribute, a nested block and a computed inside the block never saw the new data, also when the condition reads the select through one or two computeds, and also when repeated. The reverse order tears. But see N1 |
| 1b-B5 component rows | Through X3 or its workaround | The workaround is enough, see X3 |

## Findings

### N1. Blocking: `Shell.frame` needs a page inside a page, and the natural way to write it brings B3 back

Every screen but two goes through `Shell.frame: Screen.t => Screen.t`. It joins the shell's needs with the screen's, so the page holds both, while the inner `view` wants a `Page.t` of its own data. The design has no function that makes one from the other. `Page.select` gives a signal, not a page, and an inner `action`'s `~assume` works on the inner data and has to be lifted to the outer.

The obvious way is an inner page whose `data` is a `select` of the outer one. It is made before the view runs, so it is the *first* select, and would be written before the selects the view makes. That is the order that tears.

- **Evidence.** A block that closes and a leaf inside it, in one batch. Condition written first: the leaf is not run. Data written first: the leaf runs on the new data, its `getOrThrow` throws out of the push, and the block stays on screen.
- **Resolve.** Add the operation to "The pieces", with its type, and state the order: all selects at every depth, then every `data`, inner ones included. Test it with a framed screen whose condition closes.

### N2. Blocking: with X2 refused, isolation needs a rule, a check and a test

The constraints table and "What the designs share" rely on nothing staying subscribed on the server. Without X2 the text only mentions, in one sentence, "a ban on effects that read module-level signals".

- **Resolve.** State the rule positively: **in code that renders, an effect goes inside `View.onMount`**. That is documented (`View.resi`: `Effect.run` inside it is released with the component, and it never runs during server rendering). Confirmed by running: nothing on the server; in the browser it runs, and stops when the component goes. Have the check script reject `Effect.run` and `Effect.runWithDisposer` elsewhere in `shared` and `ui` packages, and module-level signals there. Include an effect written by the rule in the isolation test. Correct decision 21 and the status table.

### Minor

- **N3. `changed()` is not said to raise the revision.** Only "each successful command" does. A command's answers read before a change in Accounts and arriving after the stream's answers would carry the same number, and could replace newer data. Let `changed()` raise it too.
- **N4. Selects of removed components.** The page keeps its selects, but nothing says they leave with the component that made them. They would pile up in a block that opens and closes. Worse, the select of a component inside a closing block is still computed from data it was not written for, and if it throws, the whole push fails. Drop them with `View.onCleanup`, and keep the old value if one throws. By reading.
- **N5. `App.screen` can throw** inside the `Async` fetch, for example on a malformed `%` in the path. Then `current` fails, and `isPending` throws, which "`open_` never rejects" was meant to exclude. Wrap that call too.
- **N6. `next` on the sign-in page** comes from the URL and is followed after signing in. Accept only a path of this site, and not `//host`. Pages with a viewer's data should be sent with `Cache-Control: no-store`.
- **N7. The bundle check and the purity check** are described, and their failure is not tested. Each needs one planted violation to show that it can fail.

The eight questions are answered and the principles hold. `select` and the form rule remain the weakest point, and the design says so.

## Job 2: the changes to Xote

The existing suites cannot tell the copies apart: 263 of 263 synchronous tests pass in each, and 76 of 77 asynchronous ones, with the same failure ("a failure thrown outside any boundary…") in the untouched copy. So **no existing test covers any of the three**. The export snapshot and the package boundary test pass.

### X1. MAKE

**Reproduced.** Flag set to true, false, true after hydration:

| Block | Untouched | Mounted | With X1 |
|---|---|---|---|
| Between two texts | `[]` `[]` `[]` | `[X]` `[]` `[X]` | `[X]` `[]` `[X]` |
| Only child, last child, two adjacent blocks, inside a component | Never appears | Right | Right |

In Chromium: `[]` before and `[X]` after.

**(a) Blocking: yes.** There is a workaround, content in every `else`, and it is not a natural one. `else { View.null() }` is the form `AGENTS.md` teaches, and the design's own button and `Outcome` use it. The fault is silent and depends on the *data* at render time, so a block works for one ticket and not for another. Nothing can check for it.

**(b) Correct and smallest: yes.** Every collected node is a sibling under `walker.parent`, so the old lookup gave the same parent whenever it gave one. X1 alone, without X2 and X3, passes the same tests.

**People who only use the UI library:** no effect unless they hydrate. Those who do get one more `<div style="display: contents">` per block that starts empty, as after a mount. A CSS rule such as `:empty` or `:last-child` around such a block can match differently, and blocks that never appeared now do.

**Condition.** Its own `fix:` commit, with a hydration test for an empty block between siblings and as an only child.

### X2. DO NOT MAKE

**Reproduced.** An effect in a component body, rendered once on the server for `/A`: `/A sees /A`, `/A sees /B`, `/A sees /C`. A computed made in a body did not run again.

**(a) Blocking: no.** The natural workaround is `View.onMount(() => Effect.run(…))`, see N2. The repository's own documentation site guards its effects in another way, with `if SSRContext.isClient`. Nothing in Design C needs an effect during a server render: `Page.select` no longer is one, and screens get their location as an argument.

**(b) Correct: it does what `SSR.resi` says. It is small, but not harmless.** What changes without a warning for existing users of server rendering:

| Use | Today | With X2 |
|---|---|---|
| An effect that computes a first value into a signal | HTML shows `4` | HTML shows `0`, and the browser corrects it after hydration |
| A module-level store built on first use, with an effect, when that first use is in a server render | The effect follows the store for the life of the process | **The effect never exists**, also for later code outside a render |
| `runWithDisposer`, then `dispose` | The body and its cleanup run | Neither runs; `dispose` is safe |
| `View.onMount`, and effects inside it | Do not run | The same |
| An effect made outside a server render | Runs | The same |
| The fallback of a `Suspense` around an effect that waits | Shown | The same |

The second row is a new silent failure and is not mentioned in the design. A change like this deserves its own issue and a release note.

**An alternative for that issue:** give a server render an owner and dispose of it at the end. I tried it: the HTML stays the same (`4`), and A's effect no longer ran for `/B` and `/C`. It is not ready, because `View.onCleanup` callbacks then run on the server, which breaks an existing test ("server rendering runs no hooks"). It also stops the effect in the second row, though after its first run.

### X3. DO NOT MAKE

**Reproduced.** Hydrated rows `a b c`, each a component. In order: reversed, only `a`, a new object for `a`:

| | Reversed | Only `a` | New `a` |
|---|---|---|---|
| Untouched | `abc` | `abc` | `abca` |
| Mounted, or with X3 | `cba` | `a` | `a` |
| Untouched, row written `<li><TicketRow /></li>` | `cba` | `a` | `a` |

In Chromium, reversing with new objects gives `abccba` before and `cba` after. A row that is a bare `if` or `switch` has the same fault, which the design does not say.

**(a) Blocking: no.** `<li>` at the list and the component inside it is the shape `AGENTS.md` shows, and good HTML for a list or a table (`<tr>`). The root of Design C is already a plain `<div>`. Unlike X1, the workaround is one visible place per list, and the fault shows on the first change of any such list, whatever its data.

**(b) Correct: yes.** Tried with component, nested component and conditional rows: order, removal and replacement match a mount, and a moved row keeps its element. A row that renders empty text, `View.null()`, is still wrong in a hydrated list (`bbc` for `bc`), before and after. I found nothing smaller: the search has to run after hydration, because a conditional row gets its element only then. Comments of removed rows stay behind (14 nodes, against 2 after a mount), as today.

**People who only use the UI library:** none unless they hydrate.

**Condition.** Write the rule in the kit's documentation and the app's `AGENTS.md`: *the root of a row is an element, not a component or a condition*. Test a reorder and a push after hydration. X3 is worth its own issue, and I would approve it there.

## What the design has to change because of this

1. "Changes to Xote", the summary, and decisions 3 and 21: only X1 is made. X2 and X3 move to "Observed, not proposed", with their workarounds.
2. The row rule and the effect rule go under "The pieces" and under "What it does badly", since they are two more conventions.
3. N1 and N2.

## Not verified

Browsers other than Chromium. The kit, since there is none: streams, stamps, rounds and equal-part reuse were read only. The PPX, as this machine has no OCaml: my trees use the functions it compiles to. The documentation site was not built with the changes.
