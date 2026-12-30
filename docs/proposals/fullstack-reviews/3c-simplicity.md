# Review 3c: simplicity

Reviewed: commit `a0adbdd`, in a clone. Question: what can be deleted or merged? I read the mission, the README, `AGENTS.md` and all code under `fullstack/` before the decision log. The log was then used only to see whether a proposal had been rejected before.

**Verdict: pass, nothing blocking.** The model is small and coherent. The weight is around it: hand-written codecs for trusted data, and a check that parses ReScript. The deletions below that I carried out remove 322 lines net (398 out, 76 in), of about 6,700. `npm test` passed after findings 1, 4 and 5, browser included. After 2 I ran the unit and store tests, and after 3 only the compiler; the full runs after 4 and 5 include both. Finding 6 loses one planted violation, as described there.

The work is on branch `exp-trust` of the clone, one commit per finding. The clone is temporary, so each finding says enough to repeat it.

## What a feature costs

Experiment: `category: General | Billing | Technical` on a ticket, chosen in the new-ticket form, stored, and shown on the detail screen. The first row is the code as it is, with every test passing. The second has findings 1 to 6 applied; its suite stopped at finding 6's one planted violation, before the browser tests.

| | Files (without tests) | Lines added, without tests | Of those in `TicketCodec` |
| --- | --- | --- | --- |
| As it is | 11 (7) | 85 | 34 |
| After findings 1 to 6 | 11 (7) | 61 | 12 |

| Other additions | Files | Lines | |
| --- | --- | --- | --- |
| A command, `Reopen` with its own error | 5, one a test | 38 | 26 are the button. "The server needs nothing" is true. Domain tests run only |
| A query | 3 | not built, counted by reading | `Api.res` twice, `Service.res`, a codec |

Commands are cheap, and that part of the model works. Fields are not, and more than a third of the lines are the codec.

## Findings, by value

### 1. Minor, the largest saving: codecs for what the server tells the browser

**Goes:** `Query.output`, `Commands.error`, and the codecs of `person`, `message`, `summary`, `ticket`, `actor`, `desk`, `field`, `error` and `user` (with `UserCodec.res`), and their tests. **Saved: 232 lines net**, 12 of them in the kit. `TicketCodec.res`, at 284 lines, is longer than the domain module it serves (179).

**Why it can go.** The stamp already guarantees that a page takes answers from its own build only. Both ends are then the same types, compiled together, and records and variants are plain JSON at run time. Such a decoder checks our own compiler. The other direction is untrusted and keeps its codecs: `command`, `filter`, and query inputs.

It also removes a trap the README does not mention. Every field is written once in the type and four times in the codec, and the compiler checks only half. I deleted `"updatedAt"` from `summary`'s `encode`: it compiles without a warning, and every list then fails to decode. "Follow the compiler: codec, stores, tests" is wrong for that half.

**Proof.** Two named casts in `Codec`, `toBrowser` and `fromServer`, used in `Needs.ask`, `Page.action`, `Server.answer` and `Server.handler`. All tests pass, browser included. The hand-written JSON in `server_test.mjs` changed in 8 places.

**Lost, and to be said in the README:**
- `encode` is a whitelist. Without it, a record coerced with `:>` carries its extra fields to the browser. Nothing here coerces, but `(account :> user)` would send a password hash. The security reviewer should agree first.
- Answers must be plain data: no dates or maps, and no `option` inside an array.
- The JSON is ReScript's (`{"TAG": "Invalid", "_0": …}`), which is worse for a client in another language.

**Do not go further.** I also removed the codecs of `Wire`'s own messages. That breaks the reasoning, because `stale` and a `Stale` reply are what crosses builds. In the test that sends `"build"`, the page reloaded for ever. Keep the envelope's codecs.

If this is refused, do finding 2 and correct the README.

### 2. Minor: every plain variant is written three times

`statusName`, `statusOfName` and a codec, and the same for `assignment`. `role` has the first two. One helper replaces the last two of each:

```rescript
let named = (name: 'a => string, all: array<'a>): t<'a> => {
  encode: value => JSON.String(name(value)),
  decode: json => all->Array.find(value => JSON.String(name(value)) == json),
}
let status = Codec.named(statusName, [Open, Closed])
```

The compiler still checks `name` for every case, and the two directions cannot disagree. The store can use the same codec for its column. **Saved: 21 lines net**, 28 in Ticketing. **Lost:** the store's message no longer names the unknown status. With findings 1 and 2, `TicketCodec.res` goes from 284 lines to 94.

### 3. Minor: `Ticket.t` repeats `Ticket.summary`

Six fields are declared twice. `type t = {...summary, messages: array<message>}` says what the comment says now ("a summary and its messages"). **Saved: 5 lines, and one place per field.** Nothing is lost.

### 4. Minor: the `queries` lists

**Goes:** `queries` in both `Api.res` files, in `Wiring.res` and in `Server.config`, with the start-up check. **Saved: 20 lines net and one step in "a query".**

The list exists to catch forgetting, and has to be remembered itself. I removed `desk` from the list and its answer from `Service.res`: it compiles and **the server starts**. So the README's "the server does not start without that" is true only for somebody who remembered the list. Without it, the first request logs `No answer for the query "…"` and what to do.

**Lost:** the case where the list is right and the answer is missing is found by the first visit, not at the start. The check for two answers with one name stays.

### 5. Minor: two pairs of types that say the same

- `Crashed(ref)` and `Denied(Failed(ref))`. `Denied.Failed` is documented as "a fault, with a reference", and so is `Crashed`. `Outcome` already matches both with one line. Delete `Crashed` from `Connection.problem` and `Wire.result`.
- `Client.link` (`Live | Offline | Outdated`) and `Connection.status` (`Settled | Loading | Offline | Outdated`). Use `status` for both and add `Loading` in the computed.

**Saved: 7 lines and four constructors.** Nothing is lost.

### 6. Minor: the boundary script parses ReScript

`moduleValues` is a 45-line scanner with a bracket stack, and the hardest code in the directory. The sources are formatted, so indentation shows what is at module level. My version is 8 lines. 26 of 27 tests in `boundaries_test.mjs` pass. **Lost:** a map beside a function in one record, `{get: () => 1, seen: Map.make()}`. The script says itself that it "catches mistakes, not somebody who hides one". **Saved: 37 lines.**

Spend three of those lines on the rule that matters more, finding 7.

### 7. Minor: the one hidden behaviour that remains

`page.data` and `Page.select` are two ways to read the same thing. The wrong one compiles, looks right, and wipes a half-typed form when somebody else acts. This is rule 5 of `AGENTS.md`, and "nothing checks the others". It is the closest the design comes to breaking principle 1.

It cannot be deleted without changing Xote. A check can be a pattern: `(if|switch) [^{]*Signal\.get\(page\.data\)`. It has no match in the sources today, so it could be added now. It would not see a read inside a helper.

### 8. Minor: names that mislead

| Name | Problem | Instead |
| --- | --- | --- |
| `Unsent(problem)` | Three of its four cases were sent, and `Unreachable` says the change "may have been made" | `NotDone`, or `Unanswered` |
| `shown` | `App.shown` is a screen, `Wire.page.shown` and `reply.shown` are answers, `Client.shown` is a signal, and `isNewer` binds it to a revision | `answered` for answers |
| `desk` | A type, a query, a field and the app's name. It means "who I am and who the agents are". The README uses `Api.desk` without saying so | `people` or `staff` |
| `Browser` | The kit's record of effects, and the app's `main` | `Main.res` in `app/ui`, as on the server |
| `Outdated` | A status and a problem in the same module | Acceptable. Say so if it stays |

### 9. Minor: settings with one value

- `NodeHttp.serve(~maxBytes)` has one caller and one value. Make it a constant.
- `Client.start(~rootId)` has to equal a string in `Document.res`, while the other element's id is the constant `Wire.pageId`. Two rules for one job. Make both constants, or let the kit write the root element.
- `App.denied` returns a `Screen.t` that "must have no needs", checked when somebody is denied. A function to a title and a node says so in the type, and the exception goes.

I did not build these.

### 10. Minor: the documents

- The README is 1,541 words, six to seven minutes. It meets the limit and explains the model by itself. The first paragraph is excellent.
- It **shows no code**. Eleven concepts are described in a table, and the reader never sees a query, a screen or a `select`. Fifteen lines, such as a trimmed `NewTicket.screen` with its query, would replace half the table.
- "Facts", "stamp" and "assumption" are explained. "Desk" (finding 8), "bounded context" and "codec" are not.
- `AGENTS.md`: "Both `Browser` tests and `npm start`" does not parse. Write "The browser tests and `npm start`".
- `fullstack.md` has 9,801 words. The section on design C (4,358) and "What the slice taught" tell what the README and the decision log tell too. Each fact has one home by the root's own rule. Keep the comparison of designs and cut C to what the README does not say.

## What I looked at and would keep

- **The packages.** Nine, with 332 lines of `rescript.json`, are a lot. They are what makes a wrong import a compile error. `kit/testing` holds one 13-line file, but merging it would put test code into a runtime package.
- **`Screen.frame` with a page of its own.** The header's data cannot change while a page is open, so today it is more than needed. Without it, a live header would bring tearing back.
- **`Browser.t`, `Reuse`, `Sqlite.migrate`, the two stores.** Each has two users or a test that needs it.
- **`Client.res`,** the longest file. I found no phase or field to remove besides `link`.

## Coherent, or a copy?

Coherent. One idea, a screen is a question the server keeps answering, explains needs, streams, commands and the lack of a cache. No concept is there for symmetry.

It is not new, and the documents should say so. A server that pushes again what an open view depends on is the family of Phoenix LiveView, Meteor and Convex. What is its own is that the same pure `decide` serves the server, the button and the optimistic view. The "Comparison" in `fullstack.md` sets design C only against A and B, and names no existing approach.

## "Not wanted"

| | |
| --- | --- |
| File routing, server components or actions, route caches, build-time magic | None. Routes are one `switch`, and the bundler has one entry |
| ORM, injection container, decorators | None. SQL by hand, and arguments. `@xote.component` is Xote's own |
| A second reactivity system, or a client store | None. `Page.internal` keeps the last answers of the open screen, and they go with it |
| A heavier Xote core | Not affected by the kit. I did not review the correction X1 |
