# Report: Xote Live, a proof of concept

This is the handover of an agent run that designed, built and reviewed Xote Live, fullstack support for Xote. It can be read on its own. The final audit passed it with corrections, which are made here; [Open findings](#open-findings) says what is left.

## The idea

**A screen is a question, and the server keeps answering it for as long as the screen is open.**

- A screen says what it needs as a plain value. The server answers that before it renders the page, again in the reply to a command, and again whenever another command or a form has changed something.
- The browser has the latest answers for the open screen and no cache, so nobody has to decide what is stale.
- A business rule is one pure function. It decides on the server, tells the browser whether to offer a button, and gives the result that shows before the server has replied.

**The price:** every successful command answers every open screen again. That suits an internal tool and not a public site with many writers.

## What was built

Everything is in [`fullstack/`](../../fullstack/), outside Xote's `src/`.

| Part | What | Lines of source |
|---|---|---|
| `live/shared`, `live/server` | The reusable packages, `Live` and `LiveServer`. Private, not published | 1,570 and 1,241 |
| `examples/minimal` | A guestbook, the starting point to copy | 115 |
| `examples/lunch` | A lunch poll with passwords and SQLite, first written by a newcomer agent | 495 |
| `examples/chat` | Chat rooms, added at the user's request. For one message, 200 open pages took 43 ms and 1.5 MB on one machine, because each gets the whole list again | 459 |
| `examples/desk` | The support desk, the test application: tickets, roles, filters, forms, live updates, in two contexts | 1,536 |
| `scripts` | Build, boundary check, test runner, `npm run dev`, `npm run new` | 530 |

Lines include comments and interface files, and leave out tests, styles, generated files and JSON. A server is `Server.start({app, assets, session, contexts})`.

Run it, with Node 22.13 or later, in `fullstack/`:

```bash
npm install
```

```bash
npm run example desk
```

```bash
npm test
```

Sign in as `ada@desk.test` (agent) in one browser and as `carl@example.test` (customer) in another. The password is `demo`. The browser tests need Playwright with Chromium; without it they are skipped, and the output says so.

## "Done means"

| Item | State | Evidence |
|---|---|---|
| One command installs, one runs, one tests | Met | The three above. From a fresh clone, install took 2 s and `npm test` 40 s, with everything passed; the desk and the three examples served a page there. The final audit did the same: 1.6 s and 44 s |
| A trace from click to storage and back, in the README | Met | "The trace" in [`fullstack/README.md`](../../fullstack/README.md). Review 5a followed it step by step before the last changes, which left its steps as they were. The final audit followed all 11 steps again |
| Domain tests without server, DOM or database | Met | `npm run test:domain` |
| No server code in the client bundle, proven by a check | Met, for modules | `scripts/check-boundaries.mjs` compares the bundler's own list of modules with what is allowed, and searches the text for words only a server has. `tests/boundaries_test.mjs` plants violations. A secret that somebody types into shared code is **not** found |
| Concurrent SSR requests share no state, proven by a test | Met | 500 renders at once in `Server_test.res`; 400 page loads of four people, and 12 streams with 80 commands, in `server_test.mjs`. Review 3b planted a shared answer to see what a mix-up looks like, and the tests now catch such a plant. The final audit planted another, and six tests failed |
| README under 10 minutes, and a short `AGENTS.md` | Met, by count | About 2,500 words, a third of them in tables. No person has timed it |
| Newcomer test | Met, three times | [Below](#the-newcomer-tests) |
| Honest comparison, and what production needs | Met, as far as we can judge ourselves | [Below](#compared-with-the-usual-approaches) |

## The newcomer tests

Each newcomer was a new agent with a clone and one task, and no other context. Their logs are kept unedited: [4a](./fullstack-reviews/4a-newcomer-priority.md), [5b](./fullstack-reviews/5b-newcomer-notes.md), [5c](./fullstack-reviews/5c-newcomer-lunch.md).

**1. Ticket priority.** It worked, with a migration, and is in the app as it was written.

- *Read:* the README, `AGENTS.md`, nearly all of Ticketing, the tests, and a little of the kit. It also read Xote's hydration source, to find a bug. It never opened the design or the kit's README.
- *Changed:* 18 files. 9 in Ticketing, the example data, the styles, 5 of tests, 2 of documentation. Nothing in the kit or the server's `Service.res`.
- *Went wrong:* searching on a freshly loaded list did nothing, **a bug that four reviews and our browser tests had missed**. A test showed only a reference and not the reason. Nothing said how to write a `<select>`, or that a new field also has to be added to the filters.
- *Changed because of it:* a fix in Xote (X4 below). Browser tests fail on any warning of Xote, and each has a server of its own. There is one component for choices, and the recipe for a new field lists what the compiler does not see.

**2. Internal notes that customers never see.** It worked, and the app's code compiled and passed at the first try. It is not merged, since it was a test of the documents.

- *Read:* the two guides, Ticketing, the tests, and three files of the kit to be sure about streams.
- *Changed:* 15 files. 9 of the app, 5 of tests, the README.
- *Went wrong:* the documents said nothing about hiding part of an answer from some people. **Nothing would have noticed a forgotten filter.** A rule about forms seemed to forbid the right solution. The example data could overwrite tickets.
- *Changed because of it:* a recipe that recommends two types, stored and shown, so that a forgotten filter does not compile. A clearer rule. Example data that never replaces anything.

**3. A lunch poll from nothing.** It worked. It is `examples/lunch` now, in simpler form.

- *Read:* about 45 files, for an app of 14 source and configuration files.
- *Wrote:* 909 lines, of which it called some 300 ceremony. It edited five existing files to add one app.
- *Went wrong:* a second click while the first was being sent was lost, silently. It had to copy the password code. Two scripts had lists of files by hand, and leaving an app out of them gave no message.
- *Changed because of it:* the commands of an action are sent in order; the kit hashes passwords; the build, the check and the tests find packages by themselves. The poll was 842 lines after that. Starting an app was still six steps then. Now it is `npm run new`.

## Decisions most worth questioning

The full log is [`fullstack-decisions.md`](./fullstack-decisions.md), and the designs that were compared are in [`fullstack.md`](./fullstack.md).

| Decision | Alternative rejected | Why it may be wrong |
|---|---|---|
| Answer every open screen again after each command | Name stale topics after a command, and refetch those (design A) | The cost grows with open screens times commands. A was refused because a wrong topic shows old data without an error |
| State is stored, and not the events that led to it | A shared log that both sides fold (design B) | There is no history of who did what. B is poor at lists and at hiding parts |
| Each value that travels has a codec, described once in the kit's own way (decision 65) | A schema library, Sury, which needs `eval` and would nearly double the script. Or sending plain data without checking it | tRPC needs none of it, and the kit has casts for it that the compiler does not check. In return, what a codec leaves out is not sent |
| Two npm packages per context | Directories in one package, with a script as the only guard | Many small configuration files. In return the compiler itself refuses most forbidden references |
| A check that reads source text | An analysis with types | It finds mistakes, not intent, and misses some mutable values. Its patterns depend on the formatting |
| The kit does the HTML, sessions, headers and origin checks | Each app wires them, as in the first version | More happens that an app does not mention, against the first principle. A table in the README lists all of it. The kit's server grew by more than the desk saved |
| Commands wait for each other, and the same one twice in a row is sent once | Ignore, or keep only the latest | A refusal in the middle is told only when the last one has settled |
| `node:sqlite` | A package from npm | Node calls it experimental, and it blocks the process. In return there is no further runtime dependency |

## What the requester decided on the way

- **`Async` is the default for async work.** The open screen is one `Async` value over the location. Commands are plain promises, because an `Async` value runs again when something it reads changes, and could send a command twice.
- **Bugs in Xote may be fixed if they block this work.** Two were.
- **A chat example and a watch mode** were asked for: `examples/chat` and `npm run dev`. So was moving the support desk, which used to be in `contexts/` and `app/`, to `examples/desk`. The reviews name the old places.
- **Shorter codecs**, after asking about Sury. The apps lost some 260 lines, and the kit gained 61.
- **The name is Xote Live** (decision 69). It was "the kit" before, in `kit/`, with the modules `Kit` and `KitServer`. This report still says "the kit" for it in places, and the reviews, the design and older decisions do throughout.
- **Less wiring.** `Live.Form` took over what every form repeated, and `npm run new` makes a new app. Decisions 66 and 67.
- **Setting up a server should be simpler.** This gave `Server.start`. The lines the desk writes for its server, storage of accounts and Vite went from 462 to 203 at that point.
- **Scaling is put off** (decision 63). It is under [Before production](#before-production).

## Changes to Xote

Two fixes, each in a commit of its own with a test, and each agreed by a reviewer who had not written it. `docs/agents/reactivity.md` has one line changed.

| Commit | Problem | Change |
|---|---|---|
| `8a44d82` (X1) | A block that was empty on the server never appeared after hydration. The message for a refused command was lost | `Hydration` takes the parent from its walker, not from the block's first node |
| `6861685` (X4) | `View.null()`, or two static texts in a row, shifted hydration by a node: handlers landed on the wrong element | `Hydration` steps over a node only if it is a text |

These were found and **left alone**, because they did not block:

- Effects in a component body run during a server render and stay subscribed, although `SSR.resi` says they do not run. Here a rule and a check keep them inside `View.onMount`.
- After hydration, a keyed row whose root is a component cannot be moved or removed. Here each row is an element.
- An `ErrorBoundary` does not catch a failed `Async` value that is also read outside any boundary. **The test for this in `tests/AsyncTests` fails, also on an untouched `main`**, and CI does not run that file. So `npm test` in the root stops there. The other suites pass when run one by one.
- `Computed` with `~equals` does not keep a block from rendering again. `Router.link` takes over Ctrl-click. `SSRState.generateScript` lets `</SCRIPT>` through. Interface files do not compile in a package that uses the PPX. The documentation of `renderToStringWithRoot` is wrong about its wrapper.

## Compared with the usual approaches

This comes from general knowledge of these tools, not from building the same app in each.

**Better here**

- No cache keys, invalidation or refetching, and so no mistakes in them.
- One rule in one place for the server, the buttons and the optimistic result. A refusal needs no code to undo anything.
- Other people's screens stay up to date without a line of code.
- Ordinary references all the way: no routes by file name, no directives, nothing that decides at build time where code runs.
- What the server can send is written out, and the bundle is checked.

**Worse here**

- More work for the server per change than anything that tracks what changed. Convex and Phoenix LiveView do, and are proven in production.
- More code to declare an operation than with tRPC, where types are inferred: a codec names every field again.
- Little works before the script has loaded: links, searching, and signing in and out. Remix-style forms work without one.
- No streaming of parts of a page, no code splitting, no work offline, and going back asks the server again. The desk's script is 29 kB gzipped, Xote included, and holds every screen.
- One process, one author, no users, and no ecosystem.

### Before production

1. **Less answering, in this order.** Limit how often a screen is pushed to. Then answer only screens whose data changed: a store can record what each answer read and what each command wrote, so that nobody declares it by hand.
2. **More than one process.** PostgreSQL behind the same store records, a revision that all processes share, and a way to tell the others, such as `LISTEN/NOTIFY`.
3. **No stream for anonymous pages** on a public site.
4. **Limits:** streams per person, attempts at a password, and which host names are accepted.
5. **Paging.** The ticket list has none.
6. **Hashing and storage that do not block** the process.
7. **Operation:** metrics, a health check, an orderly shutdown, backups, and a trial behind a real TLS proxy.
8. **The bugs in Xote above.**
9. **A security review by people.**

## Open findings

**Nothing blocking is open.** The last review of the server (5a) had two blocking findings: a command could report "done" for something that was refused or not stored, and a form's function ran for visitors although the README said otherwise. Both are answered in `501b7bc`, together with what newcomers 2 and 3 met. A new reviewer checked that commit (5d) and passed it: both are fixed, and nothing was blocking. Its nine minor findings are answered in `5a138de`. The final audit (6a) then checked every item above from a clean clone, this report, and the commits nobody had seen: the chat, the shared action of the ticket screen, and `npm run dev`. It passed, with nothing blocking. **Nobody has reviewed the fixes for its own minor findings**, which are in the last commit; they have tests, and are listed in the decision log.

**Unfinished**

- In the chat, going to another room or showing older messages drops a half-typed one.
- The guestbook says nothing when the server cannot be reached. Each app words that itself.
- A change without a command or a form reaches nobody, so the poll shows yesterday until somebody acts.
- The focus is lost when another person's change removes the focused button. Going back restores the scroll position too early.
- An open page notices late that its session has expired. Commands that wait are lost on a page load, on signing out and with the tab, although the page had shown them as done.
- A context where some users have no part has no plain way to say so.
- `fullstack.md` shows shortened code, and its designs A and B were never built.

**Faked.** Nothing in the behaviour. The people and tickets are example data, with the password `demo`, added at every start while there is no agent. The poll adds its people once, and two places when a day has none at the start. The chat writes three messages, as Ada, Ben and Cleo, into an empty database, and anybody can join under any name.

**Not verified**

- Any browser but Chromium, screen readers, and phones.
- A real TLS proxy, HTTP/2, and proxies that hold back streams.
- Load on the support desk. The chat was measured with 200 open pages, on one machine (see the table at the top; the final audit got 31 to 58 ms). The other figures are from a prototype in review 1b, with little data and in one process: 31 ms per command with 200 open streams, and 55 ms with 500.
- Whether people, and not agents, find the model clear.

## How the run went

- All of it was done by agents. The builders were forks of the lead agent and shared its context. Each reviewer and newcomer was a new agent that had not worked on what it checked, and was not given the builder's reasoning. All ran on the same kind of model, so blind spots may be shared.
- There were 13 reviews and 3 newcomers. Blocking findings came up in five of the reviews: 1a, 1b, 2a, 3a and 5a. A recheck, 1c, asked for two more corrections to the design. What became of each finding is in the decision log.
- For each default that review 5a could break unnoticed, and for each new behaviour of the last round, the builder put the fault in on purpose and reports that a test failed each time, 33 of 33. No record of those runs is kept.
- The work is on a branch. Nothing was merged or published.
