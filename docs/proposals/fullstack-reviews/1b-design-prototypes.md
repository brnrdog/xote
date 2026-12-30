# Review 1b: the riskiest claims, tried in throwaway code

Reviewed: `docs/proposals/fullstack.md`, phase 1, plus the four `Async` claims added when the mission changed.

**Set-up.** Six ReScript packages in npm workspaces (`kit`, `kit-server`, `ticketing`, `ticketing-server`, `app-ui`, `app-server`) with Design C's sample code filled in, a Node server, a Vite bundle and Chromium through Playwright. `xote@7.3.1`, `rescript@12.3.1`, `vite@8.4.6`, Node 22.24. The code was in a scratch directory and is not kept. Designs A and B were only typechecked and reasoned about, apart from claim 5.

**Verdict.** Design C's model holds: load, then render synchronously, answer again, replay assumptions. Five things in the text or in Xote stop it working as written. All five have a small fix. "Changes to Xote: none is needed" is wrong, unless screens follow workarounds that nothing enforces.

## Claims

| # | Claim | What was run | Result |
|---|---|---|---|
| 1 | Package boundary | `shared` naming a `server` package; a package reached only through another dependency | **Held.** Both: "The module or file … can't be found" |
| 1 | `public` is not enforced | `Ticketing.Internal.hidden` from `app-ui` | **Held**, it compiles. So does `@module("node:fs") external` in a `shared` package, so the bundle check is needed |
| 2 | `initSSR` just before a render is safe | 600 concurrent requests, 3 users, random storage delays | **Held for the markup**: 0 wrong locations, 0 wrong data. Control with an `await` between: 597 of 600 wrong |
| 2 | … and nothing outlives the request | An `Effect.run` in a body that reads `Router.location()` | **Failed**, B2 |
| 3 | `update` with `node:sqlite` | Close and assign at once; a rule that throws; a second connection | **Held.** `Ok`, then `TicketClosed`; rolls back and stays usable. A second connection gets `database is locked` at once unless `busy_timeout` is set |
| 5 | A: edit and refetch cannot show the old value | Both orders, as plain assignments | **Failed** for the naive cache: a refetch begun earlier overwrites the edit, and restoring a snapshot removes a push |
| 8 | `Page.select` keeps a form through a push; `Computed ~equals` does not | Typed and focused, then pushed, in Chromium | **Held.** Via `select`: text, node and focus kept. Via `Computed ~equals` or `page.data`: all lost. But see B3 |
| 9 | Hydration gives the server's markup | Compared DOM before and after; checked which server nodes survived | **Failed.** Text, attributes and keyed rows are adopted. Everything under an `if` or `switch` is thrown away and rendered again, and an empty one is lost for good, B1 |
| 9 | Embedding with `\u003c` | A title of `</SCRIPT><img onerror=…>` | **Held** in the JSON script and the markup |
| 10 | Types without casts | C's samples compiled, with `Needs`, `Page.action`, `Answer`, `Handler`, `Failure` | **Held**, with one correction, M1. The essence of A's handlers and B's stream and projection also compiles |
| 11 | Any order ends in the server's state | 3000 random runs of `Page` with unordered pushes, responses, refusals and lost responses; five cases in Chromium | **Held.** 0 diverged, `busy` never stuck. A push mid-flight survives a refusal |
| 12 | `EventSource` tells offline from refused | 401, 404, 503, 204, server restart | **Partly**, M4 |
| 13 | Cost of answering again | SQLite, 1000 tickets, 2 questions per stream, one process, localhost | **Acceptable.** 200 streams: 31 ms and 207 KB per command. 500: 55 ms and 525 KB. A burst of 20 commands: 395 ms and 851 ms. Not coalesced |

Claims 4, 6 and 7 were not tried.

## `Async` as the default

| Question | Result |
|---|---|
| **1.** Old screen stays during a load | **Held** |
| Only the latest navigation wins | **Held.** A late `/a` does not replace `/b` |
| `isPending` drives a bar | **Held**, but it *throws* when the value has failed. A bar in the shell, outside the boundary, then throws out of the flush, and the boundary's fallback did not appear |
| A rejected load reaches `View.ErrorBoundary` | **Held**, once the bar catches |
| Its retry fetches again | **Held.** The area is blank meanwhile, because a failed value forgets the old screen |
| Navigating away from a failed screen | **Failed.** The next load succeeds, and the boundary still shows the failure until `reset` is called |
| **2.** Seed with `mutate`, no fetch | **Half.** `mutate` right after `make` gives a synchronous, settled value for the first render. But `make` has already called the fetch: one request |
| … working variant | On its first run the fetch function reads the location and returns `Promise.resolve(seed)`; then `mutate(value, seed)`. **0 fetches**, and later navigation fetches as usual |
| **3.** Hydration adopts the screen | `View.tracked`: **rebuilt**, early typing and focus lost. One-row `View.For`: **adopted**, both kept. `View.ErrorBoundary` around either: **rebuilt** |
| … catch | The row must have a plain element as its root. With a component as root the old screen stays beside the new one, B5 |
| **4.** Body effects run during SSR and stay subscribed | **Yes**, B2. `View.tracked`, computeds and `onMount` do not |

On the server an `Async` value is never ready, so the server must put a plain signal with the loaded screen in the same place. That worked.

`Async.make` gives the fetch no way to learn that it was superseded. If opening a screen opens an `EventSource`, the code that opens it must close the previous one itself.

**Suggested shape:** the seeded variant above, in a one-row `View.For` keyed per navigation with a `<div>` or `<main>` root. A load that is denied or fails should *resolve* to the app's `Denied.t => Screen.t` screen rather than reject. That avoids the throwing bar, the stuck boundary and the rebuild on hydration.

## Blocking

### B1. A conditional that is empty on the server can never appear after hydration

`{if … {<X/>} else {View.null()}}` renders `<!--#--><!--/#-->`. `Hydration.res` finds the parent from the first node *between* the markers. With none, the container it creates is never inserted.

- **Evidence.** Minimal page, flag set to true after start: hydrated gives `before after`, mounted gives `before SHOWN after`. In the slice, a refused "Assign to me" rolled back and **the message "This ticket is closed" never appeared**. `<Failure>` is always empty on the server.
- **Resolve.** In the `SignalFragment` branch of `Hydration.res`, use `walker.parent`, which already exists. With that one line changed in a scratch copy, both cases worked. The proof of concept depends on the npm package, so until a release it needs a workaround: always render a non-empty `else`, or keep the element and toggle `hidden`. Not tried.

### B2. An effect in a component body outlives its request and runs in others

`SSR.resi` says "effects do not run". They do, and nothing disposes them.

- **Evidence.** Rendering `/A`, `/B`, `/C` with an effect that reads `Router.location()`: A's closure ran with `/B` and `/C`. After 2003 renders, one `initSSR` ran 2003 old effects. When A's effect threw on a foreign path, **all three later requests failed**.
- **Resolve.** Smallest change: `Effect.run` does nothing while `RuntimeLifecycle.serverRendering()`, as documented. Without it: a screen gets its location as an argument, no `shared` or `ui` code reads `Router.location()` in an effect, a check enforces that, and the isolation test includes a component with an effect.

### B3. `Page.select` fed by an effect tears

The leaf inside a block runs on the new data before the condition changes.

- **Evidence.** `if Signal.get(hasAssignee) { …assignee->Option.getOrThrow… }`, then a push that unassigns: the leaf throws, the old block **stays on screen**, and every later push throws again. Traced order: `select`, `leaf undefined`, `block false`.
- **Resolve.** Do not use an effect. `Page` keeps its selects and, in one batch, writes them before `data`. Traced order is then `block false` only. That trace used bare signals, not the page. Also advise selecting the value itself: `switch Signal.get(assignee) { | Some(a) => … }`.

### B4. Every push rebuilds every keyed row

`View.For` keeps a row only if the item is the same object. Decoded JSON never is.

- **Evidence.** A push that changed nothing: all rows replaced, focus moved to `BODY`. In C this happens after *any* successful command by anyone, and once after each page load, when the first stream message arrives. `Page.select` does not help inside a list.
- **Resolve.** When answers arrive, keep the previous object wherever the new one is equal, down to array items, or skip answers whose JSON is unchanged *and* reuse equal items. The design should say so, and a browser test should hold focus in a row across a push.

### B5. Hydrated keyed rows whose root is a component cannot be moved or removed

Hydration records the `<!--lc-->` comment as the row's element.

- **Evidence.** Rows `a b c` as components. Reorder: still `abc`. Keep only `a`: still `abc`. New object for `a`: **`abca`**. Mounted rows, and hydrated rows with an element root, are right. With B4, the first push after load would duplicate a ticket list.
- **Resolve.** Write rows as `<li><TicketRow /></li>`, state it as a rule and test it; or fix the row's element in `Hydration.res`.

## Minor

- **M1. `TicketDetail.res` does not compile as shown.** A file cannot name itself, so `<TicketDetail page />` is "can't be found". Use a submodule or `make({page: page})`.
- **M2. Commands let a customer probe ids.** The query hides other people's tickets. `decide` as shown answers `Assign` with `NoSuchTicket`, `AgentsOnly` or `TicketClosed` for a missing, foreign or foreign closed ticket. Check `canSee` first. This is a small leak, but it contradicts the comment in the sample.
- **M3. Text typed before hydration is lost under any `if`.** Kept outside one. Put forms outside conditionals, or say so.
- **M4. `EventSource` gives up silently.** Any non-200 answer closes it for good with no status. A dropped connection retries about every 3 s and recovers. One 503 during a reconnect, as from a proxy in a deploy, left it closed although the server was healthy again. So send denied and outdated as messages on a 200, and reopen with a delay when `readyState` is 2.
- **M5. Seven visible tabs.** With six streams open over HTTP/1.1, the seventh page load hung past 4 s. The design states the limit but not that it blocks *page loads*.
- **M6. Sessions on an open stream.** "Looked up on every request" does not cover a stream that outlives sign-out. Look the session up on each push. From reading, not tried.
- **M7. Lost response after a commit.** The assumption is dropped and the screen is right only once the push arrives. No message tells the user which it was.
- **M8. Question URLs.** Node accepted 15,000 characters and answered 431 at 17,000.
- **M9. `SSR.renderToStringWithRoot` adds only comments**, though its documentation says it adds the wrapper `hydrateById` looks for. The page must supply `<div id="root">`.
- **M10. Coalesce pushes.** Twenty commands caused twenty full rounds. One round in flight and one waiting is enough, because of the revision.

## Not verified

Browsers other than Chromium, proxies, HTTP/2, slow clients that do not drain, real network latency, claims 4, 6 and 7, and Designs A and B at run time. The codecs in the prototype were casts, apart from the document's `person` example, so hand-written codecs for variants were not tested. The bundle was searched for SQLite code and had none.
