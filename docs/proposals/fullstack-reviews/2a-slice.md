# Review 2a: the vertical slice

Reviewed: commit `07a328f` from a fresh clone, on Node 22.24 with Chromium from Playwright. Read: the mission, the design, all of `fullstack/`, and `8a44d82`.

**Verdict.** The model works, and the server side is solid. Fix findings 1 to 6 before building on this base. Five are small faults in the kit or in the form that later forms will copy. The sixth is that the client's hardest code is almost untested.

`npm install` and `npm test` pass from the clone (2 s and 12 s).

"Browser" below means a script of my own, started through `tests/harness.mjs`, on free ports. "Mutation" means that I broke a line, rebuilt, and ran the suites.

## Blocking

### 1. The "Loading" state never appears

- **Evidence.** Browser: with `/_live` delayed by 1.5 s, click a ticket in the list. The address changes at once, the list stays for the whole wait, and `role=status` is empty throughout. A `MutationObserver` saw only `""`. On a slow connection a click looks dead.
- **Cause.** `kit/shared/src/Client.res:228`. `status` is a computed, and a computed runs once when it is made. `current` is an ordinary `ref` that is still `None` then, so the computed depends on `link` alone. It runs again only when `link` changes.
- **Fix.** Make `status` depend on the async value from its first run, for instance by creating it after `screen`. Add a browser test. Replacing `Loading` by `Settled` in the source fails no test today.

### 2. A refused reply disappears without a word

- **Reproduction.** Carl sends a reply and the request is held. Ada closes the ticket. Release the request.
- **Evidence.** Browser: "This ticket has been closed." is in the document and not visible. The form is hidden too, with Carl's text in it. He sees a closed ticket, no message, and no reply.
- **Cause.** `TicketDetail.res:101-117`: `<Outcome>` is inside the form, and the form gets `hidden` for the very reason that the command is refused.
- **Fix.** Put `Outcome` outside what the command's own refusal can hide, and state that rule next to "forms go outside conditions".

### 3. Text typed while a reply is being sent is deleted

- **Reproduction.** Send "first" with the response held, go on typing, release.
- **Evidence.** Browser: the field held "first, and a second thought" and is empty afterwards. Only "first" was sent.
- **Cause.** `TicketDetail.res:95-98`: `onDone` calls `form.reset()` whatever the field holds by then.
- **Fix.** Clear the field only if it still holds what was sent, or make it read-only while `Sending`. The new-ticket form will copy this pattern.

### 4. A refused assumption can stay on screen

- **Reproduction.** Click "Assign to me". The reply is `refused`, and its `shown` contains a `failed` answer. (I produced the reply with a Playwright route.)
- **Evidence.** Browser: "This ticket has been closed." is shown beside "Assigned to Ada", and the button is gone. This was still so 3 s later with the stream down. It lasts until a stream gets through.
- **Cause.** `Page.res:109-116` removes the assumption and leaves the write to `connection.show`. On `Failed`, `Client.show` writes nothing.
- **Related.** `Screen.show` promises "`Error`, and nothing written", but each part has already replaced `internal.answered` (`Page.res:47`). If one part fails, the others are half updated.
- **Also here.** If an `assume` function throws, `send` rejects unseen and the button stays `Sending` for good. This one is from reading, not tried.
- **Fix.** Always commit after `forget()`. Assign `answered` only once every part has been read.

### 5. A fault while signing in or out bypasses the error handling

- **Reproduction.** Hold a write lock on the database from another process, then sign in.
- **Evidence.** Browser: status **400** and an empty page. The log has a stack trace without a reference, because it came from `NodeHttp` and not from `log`. The design promises a logged request id, and that the client gets it.
- **Cause.** `Wiring.res:46-52` awaits the Accounts routes outside `Server.handle`, which holds the only `try`. Every route an app adds has this gap.
- **Fix.** Let the kit wrap the whole handler, or let `Server.make` take the extra routes.

### 6. The parts of the client that are easy to break have no tests

Each of these mutations left every suite green:

| Mutation | What is lost |
|---|---|
| `isNewer` always true (`Client.res:38`) | Order of revisions |
| Revision read after the answers (`Server.res:111`) | "May be newer, never older" |
| Reply applied although the screen was left | Same |
| Superseded navigation not closed (`Client.res:181`) | A leaked stream |
| Failed push replaces the screen (`Client.res:90`) | Typed text; listed under "What the slice taught" |
| `Outdated` ignored | Deploy handling (the design admits this one) |
| Hidden tabs keep their stream | The six-connection limit |
| Stream's `cancel` does not wake it (`Live.res:64`) | Clean-up on the server |
| Transactions removed from `Sqlite` | Atomic writes. The "rule throws" test passes because nothing was written yet |
| Origin check of sign-in removed; old session kept | Two security rules |

The behaviours themselves worked when I tried them, apart from those in this list of findings. The 3,000 random orders of review 1b were run on throwaway code, not on this code. `Client` takes its browser from a module and not as an argument, which is why it cannot be tested without one.

**Before extending:** cover at least order of revisions, a failed push, superseded navigation, and loading.

## Minor

7. **An unknown address answers 200.** `/nope` and `/favicon.ico` show "Not found" with status 200, because `App.screen` returns `Shell.denied(NotFound)` as an ordinary screen. The design promises a status code. `/tickets/zzz` is correctly 404. `/%` is a 500 with a logged stack trace, though the fault is the visitor's. By reading, the client then hydrates it with another reference, "this page"; I did not see that text change on screen.
8. **A denied push cancels a navigation.** While `/tickets` loads, the old screen's stream says `notFound`. `client.replace` calls `Async.mutate`, which drops the fetch in flight. The address is `/tickets`, the screen says "Not found", and it stays so; the next push even sets the title to "Tickets". I had to change the ticket's customer in the database, since no command does that yet. `deny` should do nothing for a screen that is not the latest one wanted.
9. **Signing out leads to `/sign-in?next=/tickets/t1`,** not to `/sign-in`, 10 times of 10. `changed()` reaches the tab's own stream before the form's navigation is done, and the tab reloads. The next person to sign in on that computer lands on the last one's ticket.
10. **A failed `COMMIT` blocks all later commands.** `Sqlite.transaction` has `COMMIT` outside the guarded part, while the design's sample has it inside. With a deferred foreign key the first commit fails, and the next transaction gives "cannot start a transaction within a transaction". No table uses one today.
11. **Going back to an older version breaks migrations.** `migrate` stores the shorter length, so the newer version runs its step again: "table b already exists".
12. **A locked database stops the whole server.** `busy_timeout` waits synchronously: another visitor's request took 1,970 ms. `scryptSync` blocks in the same way, for less time.
13. **A change of the hash rebuilds the screen.** `location.hash = "x"` empties a half-typed reply. The first skip link or in-page anchor will do that. Clicking a link to the current page should be the same, by reading.
14. **A stream request that can never work is repeated for ever.** With an address over Node's limit: five requests in 7 s, and "No connection to the server".
15. **Expired sessions are never deleted,** and an open stream does not notice expiry until the next change.
16. **Streams have no limit.** I opened 400 at once without signing in.
17. **The boundary check misses most module-level state.** Caught: `let x = Signal.make(0)`. Not caught: `dict{}`, `[]`, a record with a mutable field, `{"n": Signal.make(0)}`, a tuple, `0->Signal.make`. The design says it refuses "signals and other mutable values". A server package under `dev-dependencies` also passes.
18. **The check forbids what the design allows.** A second domain module, `Draft.res`, used by `Ticket.res` gives "uses Draft". The complete app will meet this at once.
19. **`HEAD` gives a 405,** which breaks many uptime checks.

## Does the code match the design?

Mostly, and closely. Divergences, beyond what the design marks as not built:

| Design | Code |
|---|---|
| The loading bar comes from `page.status` | Never shown (1) |
| "When a command settles, its assumption is removed" | Not if an answer failed (4) |
| Unexpected failures are logged with an id, which the client gets | Not on Accounts' routes or in a broken stream (5) |
| Not found has a status code on a page load | Not for unknown addresses (7) |
| `COMMIT` is guarded | It is not (10) |
| The check refuses mutable values; domain modules may use each other | Neither (17, 18) |
| "The shell offers a reload" after a deploy | A sentence, and no button or link |
| "The side that failed logs" what does not decode | A malformed command body or stream request is a 400 with no log |
| The header says "Phase 1: design only, nothing implemented" | Out of date |

## Principles

**The trace works.** `Assign` leads to the button, codec and rule. Two hops need a search and not go-to-definition:

- `connection.send` is a record field. Its body is in `Client.connection`.
- `Wire.command` is a path. A search finds both ends. From there the handler is found by the text `"ticketing"`.

A comment at `Page.res:104` naming `Client.connection` would close the first gap. The mission also wants the trace in the README, which is missing so far.

**Size.** The kit has 2,036 lines with interfaces, and 1,539 without comments and blank lines. Nothing in it is idle. What could go:

- `status` and `problem` are each declared twice in source and again in interfaces (`Connection`, `Page`, `Action`). One module can own them.
- `Answer` and `Handler`, four files for two constructors, fit in `Server` or in one module.
- In `Client`, the open screen is held in `showing`, `next`, `left`, `opened`, `onFirst` and in the `Async` value. Findings 1 and 8 both come from these disagreeing. One variant such as `Fetching | Showing | Left` would remove several of them. This is the simplification I would do first.
- `Denied.Forbidden` is never produced.

**Hidden from an app's author:** the kit moves focus on each navigation, asks again after 2 s, and reloads the page when the viewer changes. All three are found by reading `Client`, and none is in the README.

## What held

- **Isolation.** 400 and 500 renders at once do not mix. The test is real: an `await` planted between `Router.initSSR` and the render makes it fail.
- **Authorisation.** Removing `canSee`, the list restriction, the origin check of commands, or the lookup per push each fails a test. The redirect after signing in resisted what I tried.
- **Clean-up.** Three rounds of 400 streams, opened and dropped: 426 file descriptors open, back to 26 each time.
- **Browser.**
  - Two agents assigning at once agree on the result.
  - Slow answers with quick navigation and repeated back and forward end on the right screen, with no console errors.
  - With the server down, the assumption is taken back, the draft stays, and a pending navigation finishes 3 s after the restart.
  - After a deploy, the draft stays and the next navigation is a full load.
  - Signing in as somebody else in another tab reloads the old tab once, as the new person (5 of 5).
  - Back after signing out shows no data.
- **Bundle.** 25 kB gzipped, and no server code in it.
- **`8a44d82`.** Correct and minimal. Its test fails without the fix (263 of 264) and passes with it. The one failure in `AsyncTests` is the one the design reports.

## Not checked

Other browsers, a proxy or HTTP/2, real session expiry, screen readers, and load beyond the above.
