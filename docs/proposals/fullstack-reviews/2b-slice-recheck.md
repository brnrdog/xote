# Review 2b: the slice after the corrections

Reviewed: commit `2591797` from a fresh clone, on Linux with Chromium from Playwright. Read: the mission, the chosen design, review 2a, and the source of `fullstack/`. I did not read the decision log, so nothing here rests on it.

**Verdict: pass.** All six blocking findings of 2a are fixed, and I found no new blocking one. The app can be extended. Minors 1 to 3 are cheap now and are worth fixing first, because the next form and the next screens will inherit them.

`npm install` (2 s) and `npm test` (19 s) pass from the clone.

"Browser" means scripts of my own, with their own server, port and database.

## The blocking findings of 2a

| 2a | Fixed | What I did and saw |
|---|---|---|
| 1. Loading never shown | Yes | `/_live` delayed by 1.5 s, then a click on a ticket. `role=status` went `Loading…`, then empty, and the old list stayed meanwhile |
| 2. Refused reply vanishes | Yes | Carl's reply held, Ada closes the ticket, reply released. The message is visible, and so is the form with his text. After a reload the form is hidden, as it should be |
| 3. Typed text deleted | Yes | The field is read-only while the reply is sent, so typing does nothing. Afterwards it is empty and takes text again |
| 4. Refused assumption stays | Yes | A `refused` reply whose answers are all `failed`, with the stream cut. The assignee went back to "Nobody" at once, the button came back, and the message showed. The same 2.5 s later |
| 5. Fault when signing in or out | Yes | Write lock held by another process. Both give 500 with a reference, and the log has the same reference |
| 6. Client untested | Yes | See below |

For 6, I repeated the ten mutations of 2a, one at a time, each with the whole suite. **All ten now fail a test**, by a test whose name describes the fault. So do two of mine: never showing `Loading`, and not writing the page again after a refusal whose answers cannot be shown. An unchanged copy passes afterwards.

## Blocking

None.

## Minor

**1. A command that meets a fault outside its handler is reported wrongly.**

- **Evidence.** Browser: with the lookup of the session failing, "Assign to me" gives "The server did not reply. Your change may have been made: check before you repeat it." The server did reply, with a 500 and a reference, and nothing was done.
- **Cause.** `runCommand` awaits `config.viewer` outside the part that makes a `Crashed` reply. The outer `catch` in `Server.handle` answers in plain text, which `Client` cannot decode and takes for `Unreachable`. By reading, the text replies 400, 403 and 413 end the same way.
- **Against the design:** "the client gets the reference". The log does have it.
- **Fix.** Answer every fault of `/_command` with a `Wire.reply`.

**2. A fault in a stream has no reference in the log.** With the same fault, a stream logs a bare stack trace, from `NodeHttp`. The client recovers by itself 4 s after the fault is gone. This is the part of 2a's finding 5 that remains, listed there in the table of divergences. `streamAnswers`' `message` needs the same `fault`.

**3. Text typed before hydration does not count as written.**

- **Evidence.** Browser: script held back, "typed early" in the reply field, script released, Ada closes the ticket. The form is hidden with the text in it.
- **Cause.** `text` in `ReplyForm` starts as `""` and only follows `onInput`. The design says that the form stays while it holds text.
- **Fix.** Read the field once in `View.onMount`. The new-ticket form will copy this pattern. A field that the browser fills in again after a reload should behave the same; not tried.

**4. A navigation that is the first to hear of a deploy stops halfway.** Browser: the new stream's first message is `stale: build`. The address is the new ticket's, the heading is still "Tickets", and the banner offers a reload. It stays so until the person uses the link or navigates again, and both then work. The window is short, because an open stream normally hears of it first. For a screen that is `Fetching`, `stale(Build)` could load the page.

**5. A query that keeps failing makes the status speak every 2 s.** "No connection to the server. Trying again…" is written again on each attempt, four times in 7 s, so a screen reader may repeat it. The wording is also wrong, since the server answers. The draft stays and the page recovers.

**6. A sign-out that takes over 5 s still ends on `/sign-in?next=…`.** With the request delayed by 7 s, the streams were back before the page had left. The usual case is fixed.

**7. A failing `encode` would leave the button on `Sending`.** By reading, not tried: in `Page.send`, `commands.command.encode` runs after the assumption is added and before anything catches. The same goes for a `Needs.map` function that throws while a screen opens: that screen would never settle. Both need a bug in the app.

**8. `HEAD` for a file in `/assets` is a 404,** because `Wiring` matches `GET` alone. Pages answer it correctly now.

## The minor findings of 2a that I tried again

Fixed: unknown addresses are 404 and `/%` is 400 (7), a denied push no longer cancels a navigation (8), signing out leads to `/sign-in` (9, but see 6 above), a failed `COMMIT` leaves the database usable (10), an older version refuses to start on a newer database (11), a new hash keeps the draft (13), and `HEAD` for pages (19).

The rest are either listed in the design as costs (12, 14, 16, and the expiry of an open page in 15) or were not tried again (17, 18, and the deletion of old sessions in 15).

## Does the design match the code?

Yes, in what matters. The new parts are described as they are: the three phases of a screen, `Browser.t`, routes inside `Server.make`, `Outcome` and the hidden form, the closing of streams when a page is left, and the limits of the check. What does not match:

| Design | Code |
|---|---|
| Unexpected failures reach the client as a reference | Not for a command that fails before its handler (1). Streams log none (2) |
| The form stays while it holds text | Not text typed before hydration (3) |
| After a deploy, "the next navigation is a full page load" | Not the one that finds out (4) |
| "Samples under Design C are shortened from the code" | The rule, codec and screen samples show `OpenNew`, `ticket.draft`, `AlreadyExists` and `CustomersOnly`, and `App.screen` shows `tickets/new`. None is built. `decide` has another shape in the code. Say which samples are ahead of it |
| `kit` is 2,060 lines | 2,073 |

The README still lacks the trace that the mission asks for. The design has it, and it is correct.

## What held

- **The rewritten client.** 25 rounds of quick random navigation, with back and forward and random delays of the stream, each ended on the right screen with no status left over and no page errors.
- **Isolation.** 600 page requests at once from three people: every page had the right person and status.
- **Another person signing in in a second tab** reloads the first one once. Back after signing out shows the sign-in page.
- **A fault in a push** keeps the draft, and the page recovers.
- **Bundle.** 25 kB gzipped. My own search of it found no server code.

## Not checked

Other browsers, screen readers, a proxy or HTTP/2, a real deploy (I used made-up messages), load, and Xote's own test suite. `8a44d82` has not changed since 2a and was not reviewed again.
