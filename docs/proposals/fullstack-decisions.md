# Fullstack Xote: decision log

Decisions made while building the proof of concept described in
[`fullstack.md`](./fullstack.md). Each says what was chosen, why, what was
rejected and what that gave up. Later entries may replace earlier ones and say so.

## 1. The proof of concept is eight packages in npm workspaces

- **Decision.** Each context has a `shared` and a `server` package. The kit and the app are split the same way.
- **Why.** ReScript refuses to compile a reference to a package that is not in `dependencies`. That makes "no server code in the browser" and "contexts do not reach into each other" compiler errors.
- **Rejected.** One package with folders and a lint rule: `.resi` files hide internals but let any module name any other.
- **Gave up.** Eight configuration files, and some ceremony when adding a context.

## 2. A check script covers what the compiler does not

- **Decision.** A script checks the dependency lists themselves, use of modules a context does not list as public, and the modules in the built bundle.
- **Why.** `"public"` in `rescript.json` is not enforced by ReScript 12: `Ticketing.Internal.hidden` compiles from a dependent package.
- **Rejected.** Relying on `public`, or wrapping each context in one large interface module.
- **Gave up.** One boundary, a context's public modules, is enforced by a test and not by the compiler.

## 3. Xote from this repository, the PPX from npm

- **Decision.** `"xote": "file:.."` with `install-links=true`, and `"xote-ppx": "npm:xote@7.3.1"` for the PPX binary. Replaces the first version of this entry, which took both from npm.
- **Why.** The correction in entry 21 is not released, and the repository has no PPX binary. Tried: it installs and compiles without OCaml.
- **Rejected.** Everything from npm, which lacks that correction. A plain `file:..` link, which needs `ocamlopt` and resolves `rescript-signals` from the wrong place.
- **Gave up.** A change in `src/` reaches the proof of concept only after a new install, and Xote is downloaded twice.

## 4. Codecs are `SSRState.Codec`, written by hand

- **Decision.** Reuse the existing codec type. Records are encoded and decoded with dict patterns.
- **Why.** It exists, it is pure, and nothing is generated.
- **Rejected.** A schema library or a PPX that derives codecs.
- **Gave up.** Brevity, and a decoding error that names the field: `decode` returns an `option`.

## 5. The store's `update` takes the rule

- **Decision.** `update: (id, option<ticket> => result<ticket, error>) => promise<result<ticket, error>>`.
- **Why.** The rule runs inside the transaction, so there is no version number and no conflict error.
- **Rejected.** `load` and `save(~expectedVersion)`, with a retry loop in each handler.
- **Gave up.** Rules cannot await. Facts from elsewhere are read before the transaction and can be a moment old.

## 6. SQLite through `node:sqlite` is the real adapter

- **Decision.** Use the module built into Node 22.
- **Why.** Real SQL and real transactions with no dependency.
- **Rejected.** `better-sqlite3`, a native dependency, and PostgreSQL, a service to install.
- **Gave up.** It is marked experimental, and its calls block the process.

## 7. `SSRState`'s registry and script are not used

- **Decision.** Page data is embedded as `application/json` with `<` escaped.
- **Why.** The registry is global to the process, and `generateScript` lets `</SCRIPT>` through.
- **Rejected.** `SSRState.clear()` around each render.
- **Gave up.** Automatic restoring of signals by id.

## 8. Signing in and out are form posts with a page load

- **Decision.** Plain HTML forms and explicit server routes, outside the command mechanism.
- **Why.** They change who is asking. A page load leaves nothing of the previous user in memory, and the cookie stays `HttpOnly`.
- **Rejected.** A command that can set cookies.
- **Gave up.** One way to submit a form: there are two.

## 9. Design C, standing questions

- **Decision.** The server answers an open screen's questions again after every change. Chosen by the lead after reviews 1a and 1b; both reviewers' findings are holes in C as first written, not reasons against it.
- **Why.** It removes the work of deciding what is stale. Nothing has to be named, matched or invalidated, and there is no client store.
- **Rejected.** A (contract and invalidation): a wrong topic is silent, and its cache is a store beside signals. B (shared log): lists, read permission and old events are what it does worst, and they are most of a support desk.
- **Gave up.** Scale with many writers, an audit trail, offline work, and instant back navigation.

## 10. `Async` is the default for async work

- **Decision.** The requester said: "We should actually assume Async is the default way of async operations." This replaces the brief's "`Resource` is the stable choice". On the client, the open screen is one `Async` value over `Router.location()`, seeded with the embedded answers.
- **Why.** It is what navigation needs and nothing more: the previous value stays while the next loads, only the latest fetch settles, and `isPending` drives the loading bar. It replaces a state machine in the kit.
- **Rejected.** `Resource`, and a hand-written navigation state.
- **Gave up.** Stability: `Async` is marked experimental. It has no cancel signal, so the kit closes a superseded stream by hand, and a failed value breaks `isPending`, so the load never rejects.

## 11. Commands are plain promises, not `Async` values

- **Decision.** An event handler starts a command, and an `Action` holds its state.
- **Why.** A computed runs again when a dependency changes or on a retry, and not at all when nobody reads it. A command could be sent twice, or never.
- **Rejected.** `Async.make` over a "submitted" signal.
- **Gave up.** One mechanism for everything asynchronous.

## 12. The kit reuses equal parts of the previous answers

- **Decision.** Before writing, every part of the new data equal to an old part is replaced by the old object, down to array items matched by content.
- **Why.** Xote compares by identity, and decoded data is always new. Every push would rebuild every row and lose focus.
- **Rejected.** Comparing only whole answers, which still rebuilds every row when one changes. A key per item in the contract, which is one more thing to declare.
- **Gave up.** Some work per push, in proportion to the size of the data. A row that did change is still rebuilt.

## 13. `Page.select`, written before `data`, is how conditions read

- **Decision.** The page keeps its selects and writes them before `data` in one batch.
- **Why.** A block rebuilds whenever a signal in its condition is written, and `Computed ~equals` does not prevent it. Fed by an effect it would tear: text inside a block saw data the block's condition had not seen.
- **Rejected.** `Computed`, an effect that copies, and hiding `data` behind `select` altogether, which makes plain text clumsy.
- **Gave up.** Enforcement. Reading `data` in a condition compiles and wipes a form at the next push.

## 14. The client root is a one-row keyed list

- **Decision.** A `View.For` with one plain `<div>`, keyed by the opened screen.
- **Why.** Hydration adopts keyed lists and rebuilds conditions.
- **Rejected.** A `switch` on the current screen, or `Router.routes`: both throw the server's elements away.
- **Gave up.** An obvious reading. Conditions inside a screen are still rebuilt once, so forms go outside them.

## 15. The read rule is the first case of `decide`

- **Decision.** A ticket the actor cannot see is `NoSuchTicket` for every command, by the same `canSee` the answers use.
- **Why.** Otherwise error messages tell a stranger which ids exist and which are closed.
- **Rejected.** A check in the handler, outside the tested rule.
- **Gave up.** Nothing much. An id that is taken can still be told from a free one by `OpenNew`; ids are random UUIDs.

## 16. `Action` has a state for every outcome

- **Decision.** `Idle | Sending | Done | Refused('error) | Unsent(problem)`, with `Unreachable`, `Outdated`, `Denied` and `Crashed` as problems. The kit words the problems once, the context its refusals. `OpenNew` repeated with the same id and draft by the same person is `Ok`.
- **Why.** An optimistic change that vanishes without a word is worse than none, and after a lost response nobody knows whether the command was carried out.
- **Rejected.** `busy` and `failure` signals, which have no place for four of the outcomes. Automatic retry of commands.
- **Gave up.** `Reply` is not safe to repeat, so after `Unreachable` the user has to look first.

## 17. One stamp for "the page is out of date"

- **Decision.** Build hash and viewer hash, embedded in the page, sent with every stream and command, worked out again on every request and every push.
- **Why.** Deploy, sign-out, another tab signing in, and a changed role are one question: is this still the page for this person?
- **Rejected.** A version check and a session check with separate outcomes, and reading the session only when a stream opens.
- **Gave up.** A session lookup per stream per push. A deploy makes everyone with a form open reload and type again.

## 18. How a stream behaves

- **Decision.** Always status 200 with messages `answers` or `stale`; a heartbeat; reopened by the client when `EventSource` gives up; one round in progress and one waiting; revisions paired with a random process id; at most 20 questions per request.
- **Why.** `EventSource` hides statuses and stops for good after one bad one. A clock used as a revision could go back over a restart, and then every answer would be ignored.
- **Rejected.** `fetch` with a hand-written stream parser, WebSockets, and a revision seeded with the time.
- **Gave up.** More than one server process.

## 19. The server checks its wiring when it starts

*The first half is replaced by [entry 43](#43-the-lists-of-queries-are-gone).*

- **Decision.** Each context exports the names of its queries, and `Server.make` stops the process if one has no answer or two.
- **Why.** A missing answer compiles, and would be found by the first visitor.
- **Rejected.** A GADT with one exhaustive `answer` function per context: the compiler would check it, at the price of types few people can read.
- **Gave up.** A compile error. The name of a new query must be added to `Api.queries`, and forgetting *that* is only found at run time.

## 20. Purity and the bundle are checked by script

- **Decision.** Domain modules are listed by name and may refer only to each other and the standard library. The bundle is searched for server modules and for a planted string.
- **Why.** `Ticket.res` lives in a package that depends on Xote, so the compiler allows it to use a signal or the clock.
- **Rejected.** A third package per context for the domain, making twelve.
- **Gave up.** A list to maintain.

## 21. One correction to Xote is made, and two are not

- **Decision.** X1 is fixed: a block empty on the server appears after hydration. X2 (effects run in a server render) and X3 (component roots of hydrated rows) are left alone and reported.
- **Why.** The requester said: "We allow fixing those bugs if they're blocking." Review 1c found X1 blocking, because it is silent, depends on the data, and breaks the form `AGENTS.md` teaches. The other two have a natural workaround, and X2 would silently change what existing apps render.
- **Rejected.** Making all three, which was the builder's proposal.
- **Gave up.** Two rules for app authors: an effect in rendering code goes inside `View.onMount` (the check enforces it), and the root of a keyed row is an element (nothing enforces it).

## 22. The scroll position on going back is not corrected

- **Decision.** Say so.
- **Why.** `Router` scrolls when the location changes, before the screen has arrived. The kit could only repair it by reading the router's private history state.
- **Rejected.** That, and holding the location back until the screen is loaded.
- **Gave up.** Correct scrolling after going back to a long list.

## 23. A frame and its screen are neighbours

- **Decision.** `Screen.frame(inner, ~needs, ~view)` gives the frame a page of its own beside the screen's. One batch writes all selects of all pages, then all data.
- **Why.** Review 1c showed that a page nested in a page brings the tearing of entry 13 back.
- **Rejected.** An inner page whose `data` is a `select` of the outer one.
- **Gave up.** A screen cannot read the shell's data. If it needs the same answer, it asks the same question, which is sent once.

## 24. Tests run on `node:test`, through a binding of twelve lines

- **Decision.** `kit/testing` binds `test` and `assert.deepEqual`. Browser tests use Playwright from the same runner.
- **Why.** It comes with Node, so it adds no dependency, and it runs ReScript's output and plain JavaScript alike.
- **Rejected.** Zekr, which Xote's own tests use: its runner would be a second one beside what the browser tests need.
- **Gave up.** A ninth package, and messages that show JavaScript values instead of ReScript ones.

## 25. No interface files where the PPX runs

- **Decision.** The kit has `.resi` files and no `@xote.component`. The contexts and `app/ui` have components and no `.resi`.
- **Why.** The published PPX drops the content of interface files, and the compiler then fails with `End_of_file`. The mission allows changes to Xote where a fault blocks; this one has a way round.
- **Rejected.** Fixing the PPX, which would also need a newly built binary in every clone. Moving components to separate packages.
- **Gave up.** The compiler does not hide a context's helpers. The `public` list and the check script do, by reading source text.

## 26. The wiring is a function beside `main`

- **Decision.** `Wiring.make` takes the stores and returns `Request => promise<Response>`. `Main` picks SQLite and the port.
- **Why.** The isolation and authorisation tests must run the real wiring.
- **Rejected.** Tests that build their own wiring, which would prove nothing about the app's.
- **Gave up.** One more file between the click and the store.

## 27. A fault in a push does not replace the screen

- **Decision.** A `Failed` answer keeps what is shown, sets the status to `Offline` and asks again after two seconds.
- **Why.** One failed read would otherwise wipe a half-typed reply on every open screen.
- **Rejected.** The `Failed` screen, as designed first.
- **Gave up.** The person sees "no connection" where "the server has a problem" would be more exact.

## 28. An open screen is in one of three phases

- **Decision.** `Fetching | Showing | Over` in `Client`, and one function through which every set of answers passes.
- **Why.** Review 2a traced two faults to five fields and an `Async` value that disagreed.
- **Rejected.** Repairing the two faults where they showed.
- **Gave up.** Nothing known. The file is as long as before.

## 29. The browser is an argument of the client

- **Decision.** `Client.make` takes a record of functions, `Browser.t`. `Client.start` passes the real one and hydrates.
- **Why.** Order of events is what breaks in the client, and a test in a browser cannot choose it. It is also principle 3: effects are passed in.
- **Rejected.** Browser tests only, and mocking globals.
- **Gave up.** `Client.resi` shows four more names, marked as being for tests.

## 30. The server takes the app's own routes

- **Decision.** `Server.make` has a `routes` function, tried first and inside the kit's only `try`. It gets `changed`.
- **Why.** A fault while signing in gave an empty page and a log line without a reference. It also removes the `ref` that tied Accounts to the server.
- **Rejected.** A second function that wraps any handler: one more thing to remember, and forgetting it is silent.
- **Gave up.** The visitor sees one line of plain text and not a page of the app: when the session cannot be looked up, there is no safe way to render one.

## 31. A form is not hidden while it has something to say

- **Decision.** The reply form is hidden for a closed ticket only if it is empty and nothing was refused. Its field is read-only while a reply is sent.
- **Why.** Carl's reply and the reason it was refused both vanished when Ada closed the ticket.
- **Rejected.** Moving only the message outside the form, which still hides what was typed. Clearing the field only if it is unchanged, which leaves the sent text in front of the new.
- **Gave up.** A person cannot type the next reply during the moment one is being sent.

## 32. `Forbidden` is gone, and `Answer` and `Handler` are part of `Server`

- **Decision.** `Denied` has three cases. `Server.answer` and `Server.handler` make what `Server.make` takes.
- **Why.** Nothing produced `Forbidden`: what a viewer may not see is `NotFound`, and what a viewer may not do is an error of the context.
- **Rejected.** Keeping it for later.
- **Gave up.** An app that wants to say "this exists, and you may not see it" has to add it.

## 33. A failing test in Xote is reported and not fixed

- **Decision.** "a failure thrown outside any boundary does not stop a boundary from catching it", in `tests/Async_test.res`, is left failing.
- **Why.** It also fails on a clean `npm ci` of `main` with the Node 24.10 that CI uses. CI never runs `tests/AsyncTests`. An `ErrorBoundary` does not catch a failed `Async` value that is also read outside any boundary. The kit's one `Async` value never rejects, so it does not meet this, and the requester allows fixes only for bugs that block.
- **Rejected.** Fixing it here, or adding the suite to CI, which would turn it red.
- **Gave up.** `npm test` in the root stops at that test.

## 34. The browser makes the id of a new ticket

- **Decision.** 32 random hexadecimal digits from `crypto.getRandomValues`, one id for each form. `decide` checks the form of the id, and accepts the same draft under the same id again.
- **Why.** The sender knows where to go without an answer from the command, and sending again after a lost reply opens nothing twice.
- **Rejected.** Letting commands return values, which adds a codec to each. `crypto.randomUUID`, which browsers offer on HTTPS and `localhost` only.
- **Gave up.** An id that is taken can be told from a free one.

## 35. An agent at `/tickets/new` gets a sentence, not a status

- **Decision.** The screen says "Only customers open tickets." with status 200. The list shows agents no link to it.
- **Why.** Who opens tickets is a rule of Ticketing and has its words there already. The command is refused by `decide` in any case.
- **Rejected.** `Forbidden` in the kit's `Denied` (entry 32), and a query that exists to be denied.
- **Gave up.** A 403 on that address.

## 36. Text is matched outside SQL

- **Decision.** The SQLite store filters by status, assignee and reader in SQL, and by text with `Ticket.includesText`.
- **Why.** SQLite's `lower` and `LIKE` know the letters a to z only, and the two stores must agree.
- **Rejected.** A full-text index, and registering a function with SQLite.
- **Gave up.** Every ticket that matches the rest is read, and the list has no pages.

## 37. Forms are off until the page is live

- **Decision.** `TicketForm.Button`, used for everything that sends a command, is disabled in the server's HTML. The field reads its early text when it goes live. Searching and signing in are plain HTML forms that work without a script.
- **Why.** A form sent before that would load a page and lose the text. The search has an address as its result, so it needs no script.
- **Rejected.** Commands by plain form posts: a second way to send the same thing.
- **Gave up.** Opening, replying and assigning need JavaScript.

## 38. Focus goes to the heading, and the context does it

- **Decision.** `TicketDetail.keepFocus` moves the focus to the screen's heading if the button that was pressed is gone.
- **Why.** Only the screen knows which place makes sense next. It is five lines.
- **Rejected.** A general rule in the kit, which cannot tell a lost focus from none.
- **Gave up.** The focus is still lost when somebody else's change removes the button.

## 39. What left the kit

- **Decision.** Interfaces that only repeated their file are merged into it: `Action`, `Answers`, `App`, `Codec`, `Commands`, `Connection`, `Denied`, `Location`, `Query`, `Reuse`, `Wire`, `Live`, `NodeHttp`, `Web`. `Query.make`, `Commands.make` and `Location.href` are gone. `Server.make` returns the function itself. The boundary check refuses the app's names in the kit.
- **Why.** The kit was to become smaller, and a record written as a record needs no function to make it.
- **Rejected.** Dropping `Browser.t`, `Reuse` or `Sqlite.migrate`, each of which holds up a promise the design makes.
- **Gave up.** `Server.changed`: a change made by a timer has no way to tell the open screens. The compiler no longer hides a few helpers in those files.

## 40. `onDone` is for whoever is still there

- **Decision.** The kit calls `onDone` only if the sender's screen is on show and no other was asked for.
- **Why.** It is where a form navigates. Late, it took people away from what they were doing and lost what they had typed.
- **Rejected.** Leaving it to each form, which every new one would forget.
- **Gave up.** What has to happen in any case cannot go in `onDone`. The reply form empties its field when `state` becomes `Done`.

## 41. Answers and errors keep their codecs

- **Decision.** Review 3c showed that 232 lines go if the server's answers travel as the plain values they are. The lead refused.
- **Why.** The codecs are the contract, written down, and `encode` is the list of what may leave the server. Without it a record coerced to a smaller type would carry its other fields, such as a password hash, to the browser. "Nothing hidden" comes before "simplicity".
- **Instead.** `Codec.named` for variants without contents. In codec files, warning 9 is an error, so `encode` has to name every field of a record. Tried with an invented field on `summary`: the compiler refused `encode` and `decode`, each at its line.
- **Gave up.** A field costs lines in four places of its codec. `decode` can still miss a case of a variant.

## 42. One button for every command

- **Decision.** `TicketForm.Button` submits its form or calls `onClick`. It is disabled until the page is live, and `aria-disabled` while a command is on its way.
- **Why.** Three buttons had been left without the guard. A disabled button loses the keyboard focus, and `run` ignores a second command anyway.
- **Rejected.** Hiding the actions from the server's HTML, which moves the page when they appear.
- **Gave up.** The actions do nothing without JavaScript, as before.

## 43. The lists of queries are gone

- **Decision.** `Api.queries` and `Server.make`'s `queries` are removed. An unanswered query fails when it is asked, with a message that names it and the file. A test opens every screen.
- **Why.** The list was there to catch forgetting, and could be forgotten itself: the server then started all the same.
- **Rejected.** Finding the questions by calling `App.screen` at the start: the server does not know the addresses.
- **Gave up.** Stopping at the start when the list was right and an answer missing. The test's addresses are written by hand.

## 44. The boundary check reads indentation

- **Decision.** Module-level values are found by their indentation, up to the first `=>`. The bracket scanner is gone. New patterns cover `fromArray`, `{contents:`, Belt's mutable collections, `import.meta`, unknown packages, conditions on `page.data`, SQL and the seeded sign-ins in the bundle.
- **Why.** The scanner was the hardest code in the directory, for a check that finds mistakes and not intent.
- **Gave up.** A map *beside a function* in one record, `{get: () => 1, seen: Map.make()}`, is no longer caught, and its planted test is gone. Never caught: a record with a `mutable` field, and what a function returns.

## 45. Names

- **Decision.** `Unsent` is `NotDone`, answers are `answered` and no longer `shown`, `desk` is `people`, the browser's `main` is `Main.res`. `Crashed` is gone, since `Denied(Failed(_))` says the same, and so is `Client.link`'s own type.
- **Kept.** `Outdated`, as a status and as a problem: it is the same fact in both.

## 46. What the first newcomer test changed

A new agent with a clone and one sentence of task added a priority to tickets across rules, codec, storage, queries and screens. Its own log is [`4a`](./fullstack-reviews/4a-newcomer-priority.md). It worked, with a migration, and is in the application as the newcomer wrote it. Corrections are in a commit of their own.

- **Read.** The README, `AGENTS.md`, nearly all of Ticketing, the tests, and little of the kit. It never opened the kit's README or the design. `Service.res` needed no change, as promised.
- **Changed.** 18 files: 9 of Ticketing, the seed, the styles, 5 of tests, 2 of documentation.

| What went wrong | What was changed |
|---|---|
| Searching on a freshly loaded list did nothing. **This was a bug of ours that the four reviews of phase 3 and the browser tests had missed**: a `View.null()` before the field shifts hydration by one node | The newcomer's fix. Each browser test now fails when Xote warns of anything. With the `View.null()` put back, many do. The cause is in Xote (X4), decided separately |
| A command in a server test lacked the new field, and the test showed only a reference | The reply in the test now carries `why`, the line from the log. The filter in the tests goes through the real codec. Commands stay JSON by hand, since those tests are about what somebody can send by hand |
| Nothing said how to write a `<select>`, and "Assign to" could switch to another agent while somebody was choosing | `TicketForm.Choice` for all of them, with choices that do not change. A rule in `AGENTS.md` names it |
| A test failed because an earlier one had closed the ticket it used | Each browser test has a server and data of its own |
| "A field of something stored" did not mention filters | It is a list now, of exactly what the compiler does not see |

- **Left alone: "already assigned" takes a round trip.** The browser could run `decide` first. But what it knows can be old, and it would refuse something the server allows. It would also need a second way to set an action's state.
- **Left alone: the length of the codecs.** A field on `summary` and `filter` took some 25 lines there. The ways to shorten that all lose the check that `encode` names every field, or need a record operation that ReScript 12 does not have.
- **Gave up.** The list of agents to choose from is that of when the screen was opened.

## 47. A server is an app, a session and contexts

The user asked for less wiring to set up a server, and approved the shape: `Server.start({app, assets, session, contexts})`. [The revision](./fullstack.md#the-server-api-revised) has the counts and what was traded.

- **Rejected: keep the parts separate and offer helpers for each.** Every app would still have to know all of them, and forgetting one would stay silent.
- **Rejected: find contexts by directory or register them on import.** Shorter by one line, and it breaks the first principle.
- **`Server.make` stays**: the same server as a function, for tests and for anybody with another way to listen.
- **`Wiring.res` stays**, in 25 lines and not in `Main.res`. The tests need the same contexts with other storage, and `main` listens as soon as it is loaded.

## 48. Where the revision differs from what was proposed

- **A form says whether something changed**: `Ok(response)` or `Error(response)`. The proposal woke all streams after every form. Then anybody could make the server answer every open screen again by sending wrong passwords.
- **A failed command of a visitor is a 401** and never reaches the context.
- **The session store holds entries, and the app finds the user.** It is asked for every request, so a change of rights counts at once. The kit has both stores, in memory and SQLite, so an app writes none.
- **The cookie is `Secure` unless the address is `localhost`, `127.0.0.1` or `[::1]`.** `SECURE_COOKIES=1` had to be remembered, and forgetting it was silent. *Cost:* signing in over plain `http` from another machine does not work.
- **`DATABASE` and `ASSETS` are gone.** Paths are relative to where the server is started, and the browser tests start it in a directory of their own. *Cost:* started from the wrong place, it makes an empty database there before it says that the browser's files are missing.
- **The module is still `Service`.** `AccountsServer.make` cannot be written: a package's namespace holds only modules.
- **`denied` and `signIn` of `Kit.App` are optional**, and `Client.start` has no `rootId`. An app without sign-in would have had to invent the first two, and the kit writes the element of the third. This takes back part of the outcome of finding 9 in review 3c.
- **An app without sign-in has the user `()`** (`Session.none`), and not a second kind of server.
- **Existing databases** lose their sessions: a migration drops Accounts' table, and everybody signs in again.

## 49. X4 is made

Review 4b agreed. The fix is in a commit of its own. The warning about `View.null()` is gone from `AGENTS.md`.

## 50. A context's commands give `unit`

Any type in the `Ok` was accepted and thrown away, so a refusal inside an `Ok`, or an `await` left out, was reported to the person as done (5a-1). Both are compile errors now. *Cost:* a `->Result.map(_ => ())` where the store returns the value.

## 51. `publicPost`, and no other kind

The review preferred a `Server.post` that gets the actor beside a `publicPost`. There is only the second. What somebody who is signed in does is a command, and a second way to do it would have no optimistic result, no refusal in place and no codec. The name now says what `publicAnswer` says.

## 52. An action sends its commands in order

The lunch poll needed an overlay and an effect because `run` did nothing while a command was on its way, and said nothing either. Now the commands of one action wait for each other.

- **The same command as the one before it is not sent again**, so a double click stays harmless. That compares the encoded JSON.
- **A refusal does not stop the others; no reply, or a fault, does.** After a refusal the server is known to be well. Without a reply, a command sent afterwards could overtake the first.
- **One `state` for all of them**: `Sending` until the last has settled, then the last failure if there was one. A refusal in the middle is therefore told late, and never lost.
- **Rejected: only the latest counts** (`~whenBusy=#replace`). Right for a vote, wrong for "assign, then close", and one more thing to choose.
- **Gave up.** Commands that wait are lost when the page is loaded anew or left, though they showed as done (entry 58). Buttons are not marked `aria-disabled` while sending but `aria-busy`, since they work.

## 53. The kit hashes passwords, and does not sign people in

`KitServer.Password` replaces a copy in each app, and takes the "no such person" case, whose timing gave accounts away if an app forgot it. The form, the two routes and the table of people stay in the app: what identifies a person, and what is said when it fails, differ. *Cost:* each app with passwords writes that again. The newcomer asked for a `Session.withPassword`.

## 54. The kit puts the user's id into the session's key

An app that gave only the role as `~key` let an old tab act as the next person, silently (5a-3). `Session.make` now asks for `~rights` and adds the id itself. `Session.t` became a function that gives the user and the key together.

## 55. Packages are found, and what cannot be is reported

`workspaces` in `package.json` is the one list of patterns. `scripts/packages.mjs` finds the packages by it, and the build, the check and the tests use that. The root `rescript.json` has to name each package, because the compiler reads nothing else; the build says which one is missing. The modules with rules are named in their own package's `package.json`, under `domain`, and a package with screens that names none fails the check.

- **Rejected: finding rules by a naming pattern.** It would give a file's name a meaning.
- **Rejected: a command that creates an app.** Copying a directory and following messages took six steps, each reported when it was left out: copy, rename the packages, list them, `npm install`, and change the `open` and the path in the server's `Main.res`. Review 5d found a seventh thing that nothing reported, the name of the database file; now the check does.

## 56. The lunch poll is the second example

A newcomer wrote it. It fills the gap between the guestbook and the desk, and it is the one that shows sign-in. 909 lines as written, 842 now: 17 of the password copy, 41 of the screen, 14 of the tests. The internal notes of the other newcomer are not taken over: they were a test of the documents, and the desk has enough features.

## 57. The codecs stay long (replaced by 65)

85 of the poll's 104 lines in `Api.res` are codecs. A codec from a tuple and a mapping function would be much shorter. It would put values on the wire without names, and two fields of one type could be swapped without a compile error or a readable log. A generator or a PPX would be the real answer, and is more than this proof of concept should carry.

## 58. Losing commands that wait is said, not prevented

Review 5d reloaded the page with a vote waiting: it had shown, and was gone. The kit could ask before leaving (`beforeunload`). It does not, because the page also reloads by itself when somebody else has signed in, and a person who answered "stay" would keep the screen of the one before. Telling the two apart is more code than the case deserves. It is under "Limits" and in `Action.res`.

## 59. The poll's example data

`Demo.res` holds all of it, and one call in `Main.res` uses it. The names and the password are printed at every start, as the desk does. At a start on which the day has no places, two are proposed, by way of the ordinary command.

A withdrawn place therefore stays away as long as another is left. Only when **all** of a day's places were withdrawn does the next start add the two again. To avoid that too, the database would have to remember which days had their examples, in a table that serves nothing else. A day that begins while the server runs starts empty.

## 60. The chat is the third example

Asked for by the user. It shows what the other two do not: many writers at once, a list that grows without end, and a session without a password. Nothing was added to the kit for it.

- **A name is the person.** No table of people: the name is the user's id. Whoever types the same name is the same person, and the page says that anybody can. *Rejected:* refusing a name in use, since nobody could come back after leaving.
- **"Show older" is a link with a number**, `?show=100`, so what a page needs stays a plain value and can be shared. It ends at 500, because the whole list is sent for every message. *Gave up:* it is a new screen, so a half-typed message is lost. *Rejected:* pages by "before this message", which would leave two questions to join in the view.
- **`sentAt` is `None` until the server has the message.** This one field shows "sending…" and saves the browser's clock.
- **The list stays at its end by CSS**, `column-reverse`, and works before the script does. *Not verified:* browsers without scroll anchoring, such as older Safari, where reading older messages may shift when one arrives.
- **No presence and no typing indicator.** They are not in any storage, so no question has them as its answer. They would need a second way for news to travel.
- **Awkward.** One message sends everybody the whole list, 1.5 MB for 200 people. A confirmed message replaces the assumed one, so its row is built again, and a screen reader may say it twice. `Action` tells no command by itself that it failed, so giving an unsent text back takes a list and an effect in the component. A link to another screen drops what was typed.

## 61. The buttons of a ticket share one action

Running everything after the chat was added, one browser test failed once: a command got a 422. Each control of the ticket screen had an action of its own, and actions do not wait for each other, so "Close ticket" could overtake an "Assign to me" on a slow connection. The assignment was then refused, although the person had clicked in the right order. Assigning, the priority and closing now share one action, as rule 9 of `AGENTS.md` says and as the poll does since review 5d. A test holds the first command back.

*Gave up:* they share one place for messages too. The reply keeps its own action, because its form is emptied by its own success. A reply can therefore still be overtaken by "Close ticket". It is then refused, and its text stays in the form.

## 62. `npm run dev`

Asked for by the user. One script starts the watchers of ReScript and Vite and restarts the server. There is no hot replacement of modules: it would be a second way for code to reach the browser. An open page reloads by itself, as the user asked after trying it without. `npm run dev` puts that into the bundle, a few lines in `kit/server/vite.mjs`. The server and other builds know nothing of it, so after a deploy a page still only says that a new version is out, and nobody loses what they are typing.

## 63. Scaling is put off

The user asked how the cost of answering every open screen could be reduced, was given the steps that are in the report under "Before production", and answered not to worry about it now. Nothing of it was built.

## 64. The support desk is an example like the others

Asked for by the user. `app/ui`, `app/server` and `contexts/` are now `shared`, `server` and `contexts/` in `examples/desk`, and its two test files are beside them. `fullstack/` itself has only the kit, the scripts and the tests of the checks. The scripts lost their special case: `npm run example` and `npm run dev` take the name of any app, and there is no `npm start`, which would have been a second way to do the same. Entries before this one, the design and the reviews use the old paths.

## 65. A codec describes a shape once

Replaces entry 57. The user asked about [Sury](https://github.com/DZakh/sury), a schema library for ReScript. It was tried on the poll, in a scratch copy:

| `Api.res` of the poll | Lines | Script, gzipped |
|---|---|---|
| By hand, `encode` and `decode` | 107 | 22.7 kB |
| Sury 11.1 | 40 | 42.2 kB |
| `Codec.object` and `Codec.variant` | 55 | 23.1 kB |

**Sury does not run in these pages.** It makes its functions with `new Function`, which the kit's Content-Security-Policy forbids, and its README says that there is no mode without. In Chromium no answer decoded; with the policy off it worked. Allowing `unsafe-eval` for shorter codecs would be a bad trade, and the script would nearly double.

So the kit took the idea, in about 130 lines without generated code. A description such as `s => {id: s.field("id", string)}` runs once with slots for values, which shows where each value goes. A forgotten field does not compile, so the `+9` warning is gone. The two directions cannot differ.

- **A variant keeps a `switch` for its names**, seven lines that Sury does not need. It is how the compiler asks for a new case.
- *Gave up:* the compiler does not see a case that is missing from the list, as it did not see one missing from `decode`. Before, only decoding failed; now sending does, with the name of the case. *Also:* `Shape.res` has casts that the compiler does not check. They are in one file, with tests.
- *What travels is different:* a case with fields is `{"type": name, …}`, and one without is its name. A page from before a deploy is refused by its stamp before its command is read.
- A test of the desk asked for more than 200 sets of answers, and got 180 to 213 with the old code and the new. It asks for 120.

## 66. Forms are in the kit

The user found that there is too much wiring, and agreed to a form helper and a generator. The test for what moves into the kit: a line that every app writes the same way goes there; a line that could reasonably differ stays visible in the app.

`Kit.Form` was `TicketForm.res` of the desk, which is gone. Every app had its own bindings to `value` and `preventDefault`, and its own signal for "the script runs now".

- **What is entered is in signals the app makes**, not in a form object with names as text. A wrong name does not compile, and a check such as `draftProblems` is an ordinary `Computed`. There is no second way to hold state.
- **A choice has typed values.** The `<option>`s carry positions, so a choice needs no codec.
- **The kit does not validate.** When problems show, and what they say, is the app's: only the desk does it, in two forms that differ.
- *Gave up:* the guestbook let people type on while an entry was being sent. Its fields wait now, as in the other apps, so that emptying them cannot lose anything. The chat, where people do type on, empties its field at once.
- *Gave up:* `id` is always the `name`, so no two fields on a page can have the same.
- *Cost:* 220 lines in the kit, and about half a kilobyte more script. The apps lost some 140 lines.

## 67. A new app is a copy of an example

`npm run new <name>` replaces six steps by hand. It copies `examples/minimal` or `examples/lunch`, and puts the new name where the old one was.

- **No templates.** The source is an app that the tests already run, so it cannot fall behind. The price is that a name must not be a word with another meaning in those two: the poll's namespace became `LunchApp`, and its heading lost the word "lunch".
- **It refuses names that would fail later**: those of a package or an example that is there, and of a module of ReScript, Xote or the example, since `Array.res` would hide the real one.
- *Gave up:* the configuration is still two `package.json` and two `rescript.json` per app. Sharing them would hide what a package depends on, and ReScript has no way to inherit one.
- The chat and the desk cannot be copied: one has little to start from that the poll has not, and the other has contexts with names of their own.

## 68. It is called Xote Fullstack (replaced by 69)

The user asked for a clear technical name. The packages were `xote-fullstack` and `xote-fullstack-server` already, and both names were free on npm on 1 January 2027. "Kit" was a placeholder that stayed.

- **In code it is still `Kit` and `KitServer`.** They are in nearly every line of a screen, so they are short.
- *Rejected:* names from music, such as Sanfona, which do not say what it is; "Xote Server", since half of it runs in the browser; "Xote Live", which sounds like LiveView.

## 69. It is called Xote Live

"Fullstack" says how much it covers, and not what is different about it. The user wanted another name that is clear and technical. "Live" is understood at once: what is on the screen stays up to date. `xote-live` was free on npm on 1 January 2027.

- **Everything has the one name:** the directory `live/`, the packages `xote-live`, `xote-live-server` and `xote-live-testing`, and the modules `Live` and `LiveServer`. The internal module that was called `Live` is `Streams`. The directory `fullstack/` and these documents keep their names, since links point to them.
- **The sessions keep their old name in the database**, `kit_sessions`. A database that exists would otherwise get the table a second time, and the app would not start.
- *Gave up:* it does not say that a server, sessions and commands are in it too, and it sounds like Phoenix LiveView. That is a relative, so the first idea people get is a fair one. Here the view runs in the browser, and the server sends data.
- *Rejected:* "Duplex", too abstract; "Sync", too close to Xote's `Async`; "Server", since half of it runs in the browser; "Web", which Xote is already.

## Findings of the final audit, 6a

It passed, with every "Done means" item met and nothing blocking. The lead fixed what follows. No reviewer has checked these last fixes.

| Finding | Outcome |
|---|---|
| F1–F13, statements | Corrected in the report, the README, `AGENTS.md` and the design |
| M1 `npm run dev` goes on without its watcher | Fixed: it stops, and says why |
| M2, M3 new packages, and builds beside it | Said in the README |
| M4 the chat refuses a long text silently | Fixed: it says why. Browser test |
| M5 a lost reply leads to the same message twice | Fixed: a message that is in the list does not come back into the field. Browser test |
| M6 a NUL cuts a message | Fixed for every app: `Sqlite.write` refuses such a text. Unit test. The person sees a fault with a reference, since nobody types one |
| M7 codecs without the check on forgotten fields | Fixed in all three examples: they turn warning 9 on. Tried by forgetting one |
| M8 a half-typed message is dropped on the way to another room | Under "Limits" in the README |

## Findings of review 5d

It passed with nothing blocking. These are its minor findings.

| Finding | Outcome |
|---|---|
| 1 commands that wait are lost with the page | Said, not prevented: entry 58 |
| 2 a copy of the poll uses its database | Fixed: `npm run check` wants `data/<name>.sqlite`, and step 2 names it. A violation is planted |
| 3 voting and withdrawing overtake each other | Fixed: one action. Browser test |
| 4 the guestbook deletes what was typed while sending | Fixed: it empties the field only if it still holds what was sent. Browser test |
| 5 midnight | The comment in `Main.res` says what an open page shows |
| 6 a decoder or view that throws locks its action | Fixed, with a unit test. An error that cannot be decoded is `NotDone`. When showing the answers throws, the command keeps its own outcome, since `NotDone(Denied(Failed(…)))`, as the review proposed, would tell the person that a change which was made was not. The fault is in the console |
| 7 what is dropped, in the README | Corrected |
| 8 a repeated command that is no mistake | Said in `Action.res` |
| 9 buttons with the same name | Fixed: "Vote for Noodle bar" |

## Findings of review 5a

| Finding | Outcome |
|---|---|
| 1 a refused or unstored command is "done" | Fixed: entry 50. That a handler which rejects later is a fault has a test. A promise that nobody waits for still ends the process; said under "Limits" |
| 2 `post` runs for visitors | Fixed: entry 51, and in the README's table |
| 3 a key without the id | Fixed: entry 54. Test |
| 4 `HOST=""` and `PORT=abc` | Fixed: empty is the default, and a port that is no number stops the server. Tests |
| 5 any host name is accepted | Not fixed. Under "Limits" |
| 6 `Error(Failed(…))` reaches the browser | Fixed: logged, and replaced by a reference. Test |
| 7 sixteen defaults without a test | Each has one. All 16 mutations, and 17 of what is new, were made in a copy, and each failed a test |
| 8 a proxy that hides the host | Fixed: both cases are logged with origin and host, and the text names the proxy. Test, and in the README |
| 9 images that Vite handles | Fixed in `vite.mjs`. A test builds one and has the server serve it |
| 10 silent mistakes with a route | Fixed: a path without a slash, or the kit's own, stops the start. `multipart/form-data` is a 400 that says why. Tests |
| 11 a sign-in screen that leads to itself | Fixed on both sides: a 401, and a line in the log. Tests |
| 12 advice for a missing answer | Fixed: it names `contexts` too |
| 13 `head` and `lang` "change" the headers | Corrected. That nothing from another site can be loaded is in the same table |
| 14 what an app soon meets | Webhooks and the like, and the failed promise: under "Limits". A contact form is a `publicPost`. Not stated: the list of file types, and that `actingAs` needs an actor for everybody |
| 15 stack traces, and the SQLite warning | Fixed: a 400 without a line in the log, and `node:sqlite` is loaded when a database is opened. Test for the first |

## Findings of 5b, internal notes

The feature worked at the first try. 15 files were changed: 9 of the app, 5 of tests, and the README.

| Finding | Outcome |
|---|---|
| 1, 2 how to hide a part from some people; nothing notices a forgotten filter | In "How to add…", with the advice to use two types. The kit cannot enforce it |
| 3 the time of the last change gives it away | In the same paragraph |
| 4 "Forms go outside conditions" forbids too much | Rule 6 says which conditions |
| 5, 6 the recipe for a stored field | Unchanged: the browser test in question inserts without column names |
| 7 `Seed.fill` replaces tickets | Fixed: it never replaces anything. Test |
| 8 trying with two people by hand | Under "Pitfalls" |
| 9 a stream's text in Playwright | Nothing to change |

## Findings of 5c, the lunch poll

| Finding | Outcome |
|---|---|
| 1 no password helper | Fixed: entry 53. No ready-made sign-in |
| 2, 3 a second click is lost, and the way round it breaks a rule | Fixed: entry 52. The rule gives its reason |
| 4 codecs by hand | Entry 57 |
| 5 a new day | Under "Limits" |
| 6, 7 each app writes `isLive` and the words for `page.status` | Not done. The guestbook still says nothing when the server is away |
| 8, 9 hand-kept lists, and silence when something is left out | Fixed: entry 55 |
| 10 nothing between the guestbook and the desk | Fixed: entry 56 |
| 11 when a row of `View.For` is rendered again | Not documented. It belongs in Xote's own pages |
| 12 which rules hold for a new app | Said above the rules |
| 13 to 16 names | Unchanged, except `publicPost` |

## Findings of review 3a

| Finding | Outcome |
|---|---|
| 1 `onDone` after leaving (blocking) | Fixed in the kit, entry 40. Unit and browser tests |
| 2 buttons on before the script runs (blocking) | Fixed, entry 42. A browser test looks at every button of the ticket screen |
| 3 focus after "Assign" and "Send reply" | Fixed: `keepFocus` also notices a hidden button, and buttons are not disabled while sending. Browser test |
| 4 Back before the next screen deletes a draft | Fixed: `Client.openLocation` keeps the screen on show. Unit and browser tests |
| 5 a second assignment is dropped silently | Fixed: both buttons look and read as off meanwhile. Browser test |
| 6 NUL cuts a text | Fixed: refused by the rule. Domain test |
| 7 twin messages | Fixed: keyed by position. Browser test |
| 8 7 px too wide at 320 px | Fixed: the header wraps. Browser test |
| 9 untruths in the README | Corrected |
| 10 `BEGIN IMMEDIATE` untested | Test with two connections to one file |
| 11 the email is typed again after a failed sign-in | Not done: it would have to travel in the address |

## Findings of review 3b

| Finding | Outcome |
|---|---|
| 1 nothing tests that streams do not mix | Test: 12 streams and 80 commands of four people with the same questions. It fails with either plant of the review |
| 2 ordinary spellings of shared state | The patterns are wider, entry 44, and `AGENTS.md` says "the common forms" |
| 3 the bundle check proves modules, not secrets | SQL, the seeded sign-ins, `import.meta` and unknown packages are caught. The README states the limit |
| 4 token hashes cut to 64 bits | Fixed: the whole SHA-256. Sessions from before are signed out |
| 5 `OpenNew` tells taken ids | Fixed for ids that no customer could have made. For others see "What it does badly" |
| 6 lines forged in the log | Fixed: quoted, on one line, at most 300 characters. Test |
| 7 `constructor` as a context | Fixed: a `Map`, and a 400. Test |
| 8 customers and the list of agents | Test |
| 9 limits not stated | In the README |

## Findings of review 3c

| Finding | Outcome |
|---|---|
| 1 codecs for answers | Refused by the lead, entry 41 |
| 2 `Codec.named` | Done |
| 3 `Ticket.t` repeats `summary` | Done: `...summary` |
| 4 the `queries` lists | Done, entry 43 |
| 5 `Crashed` and `link` | Done, entry 45 |
| 6 the bracket scanner | Done, entry 44 |
| 7 conditions on `page.data` | A pattern in the check |
| 8 names | Done, entry 45 |
| 9 settings with one value | `maxBytes` is a constant. `rootId` and `App.denied` stay: the app writes the root element, and `denied` is a screen like any other |
| 10 the documents | The README shows code and explains its words. "Relatives" in `fullstack.md`. That document was not cut down |

## Findings of review 3d

| Finding | Outcome |
|---|---|
| 1 `field: _` in `encode` | README corrected: a private value gets a type of its own |
| 2 advice on `Codec.named` | README corrected, and moved to "A field" |
| 3 a forgotten case is only a warning | Fixed: warning 8 is an error in every package |
| 4 the contract test needs the right value | Said in the README. The test cannot know the default |
| 5 a reply can be sent twice | Fixed: the field is emptied by `state`, with a browser test |
| 6 conditions on `page.data` | The check also sees `->Signal.get` and `? :` |
| 7 a `let` inside JSX | Under "Pitfalls" in `AGENTS.md` |
| 8 "all of the client's side" | Fixed: "without the codecs" |
| `[0]` at module level | Not caught. The pattern would refuse every constant list |

## Findings of review 2a

| Finding | Outcome |
|---|---|
| 1 "Loading" never appears | Fixed: `status` follows the `Async` value from its first run. Unit and browser test |
| 2 a refused reply disappears | Fixed: entry 31. Browser test |
| 3 text typed while sending is deleted | Fixed: entry 31. Browser test |
| 4 a refused assumption stays | Fixed: it goes in any case. All parts of a screen are read before one is written, and an `assume` that throws is logged and left out. Unit tests |
| 5 faults in signing in and out | Fixed: entry 30. The page is one line of text with the reference |
| 6 untested client | Fixed: entry 29. The table's mutations now each fail a test |
| 7 unknown address answers 200 | Fixed: 404, and 400 for an address that cannot be decoded |
| 8 a denied push cancels a navigation | Fixed: entry 28 |
| 9 signing out leads to `?next=` | Fixed: a tab closes its streams before it is left |
| 10 a failed `COMMIT` | Fixed: rolled back |
| 11 an older version and migrations | Fixed: it refuses to start on a newer database |
| 12 a locked database stops the server | Not fixed. Said under "What it does badly" |
| 13 a change of the hash | Fixed: it opens nothing |
| 14 a stream that can never work | Not fixed. Said there |
| 15 expired sessions | Deleted when somebody signs in. An open page still notices late; said there |
| 16 no limit on streams | Not fixed. Said there |
| 17 the check misses mutable values | Fixed, except a record with a `mutable` field, which needs types |
| 18 the check forbids a second domain module | Fixed |
| 19 `HEAD` gives a 405 | Fixed |
| Trace, size, hidden behaviour | The first gap has a comment. Four files are gone, and the kit is not smaller. The README's trace, and its account of focus, retry and reload, come with the complete app |

## Findings of review 2b

| Finding | Outcome |
|---|---|
| 1 a fault outside the handler looks like silence | Fixed: every fault of `/_command` is a `Crashed` reply with a reference. A command from another site is a 400 now, not a 403. A body over 1 MB still gets a plain 413 from `NodeHttp`, before the kit sees it |
| 2 a fault in a stream has no reference | Fixed: logged like the others, and sent as a failed answer |
| 3 early text does not count as written | Fixed: `TicketForm.Field` reads the field in `View.onMount`. Browser test |
| 4 a navigation that finds out about a deploy | Fixed: it becomes a page load. Unit test |
| 5 the status speaks every two seconds | Fixed: `Offline` lasts until an answer is shown, and its words cover both causes. Unit test |
| 6 a slow sign-out | Improved: the streams come back after 30 s and not 5. Beyond that it is as before |
| 7 a failing `encode` | Fixed for commands, with a unit test. A `Needs.map` that throws is not caught |
| 8 `HEAD` in `/assets` | Fixed |
| Not checked: a real deploy | Done: a browser test restarts the server on the same port with a changed bundle |
| The samples ahead of the code | The code has caught up, and the samples follow it |

## Findings of phase 1

What became of each finding. "Design" is [`fullstack.md`](./fullstack.md), with the section named.

| Finding | Outcome |
|---|---|
| 1a-1 push destroys DOM; 1b-B4 | Fixed: "A push changes only what changed", entries 12 and 13. The rule that remains is under "What it does badly" |
| 1a-2 hydration rebuilds conditions; 1b-M3 | Fixed for the screen: "The root", entry 14. Admitted for conditions inside it |
| 1a-3 command skips the read rule; 1b-M2 | Fixed: first case of `decide`, entry 15 |
| 1a-4 outcomes without a place; 1b-M7 | Fixed: "Action", entry 16 |
| 1a-5 viewer over time; 1b-M6 | Fixed: "Stamp", entry 17 |
| 1a-6 effects outlive a request; 1b-B2 | X2 refused by 1c. Rule: effects go inside `View.onMount`, with a check and an isolation test. Screens also get their location as an argument |
| 1a-7 "cannot show stale data" is false | Corrected in the comparison and under "What it does badly" |
| 1a-8 ordering; 1b-M10 | Fixed: "Order" and "Rounds", entry 18 |
| 1a-9 scroll position | Admitted, entry 22 |
| 1a-10 missing answer found at run time | Fixed at start-up, entry 19 |
| 1a-11 decode errors | Partly: both sides log the name and the JSON, and round-trip tests are required. The field is still not named |
| 1a-12 `main` not shown | Fixed: "The app: one value, two mains", with the trace |
| 1a-13 what the shell needs | Fixed: `Shell.frame` |
| 1a-14 list restriction | Fixed: `list(~visibleTo)` |
| 1a-15 staff list sent to customers | Fixed: empty for customers |
| 1a-16 button stays after assigning | Fixed: `AlreadyAssigned` |
| 1a-17 hidden clock | Fixed: `~at` is passed |
| 1a-18 purity not enforced | Fixed: check script, entry 20 |
| 1a-19 field names are strings | Fixed: `field` variant |
| 1a-20 two ways to derive a value | Justified in entry 13. No effect copies a signal any more |
| 1a-21 no limit on questions | Fixed: 20 per request |
| 1a-22 bundle check sees modules only | Fixed: planted string |
| 1a-23 `Codec.unit` does not exist | Said: the kit adds it |
| 1a-24 `Outdated` loses work | Admitted under "What it does badly" |
| 1a-25, 26 comparison leans towards C | Corrected: counted alike, A's avoidable faults marked as such, A and C called relatives |
| 1a-27 B's agent check | Fixed in B's code and text |
| 1b-B1 empty condition after hydration | X1 made |
| 1b-B3 `select` tears | Fixed: written before `data`, entry 13. To be proven on a real page |
| 1b-B5 component rows after hydration | X3 refused by 1c. Rule: the root of a row is an element |
| 1b-M1 a file cannot name itself | Fixed: a submodule |
| 1b-M4 `EventSource` gives up | Fixed: entry 18 |
| 1b-M5 the seventh tab does not load | Said under "What it does badly" |
| 1b-M8 length of question URLs | Said under "What it does badly" |
| 1b-M9 `renderToStringWithRoot` adds no wrapper | Observed; the document template has its own |
| 1c-N1 frame needs a page inside a page | Fixed: `Screen.frame`, entry 23 |
| 1c-N2 isolation without X2 | Fixed: rule, check and test, entry 21 |
| 1c-N3 `changed()` and the revision | Fixed: it raises it |
| 1c-N4 selects of removed components | Fixed: dropped by `View.onCleanup`; a select that throws keeps its old value |
| 1c-N5 `App.screen` can throw | Fixed: caught, shown as the `Failed` screen |
| 1c-N6 `next` after signing in | Fixed: only a path of this site; pages are `no-store` |
| 1c-N7 checks that cannot fail | Fixed: each check is also run against a planted violation |
