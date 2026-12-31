# Review 6a: final audit from a clean clone

**Verdict: pass. Every "Done means" item is met, and nothing is blocking.** The three commits nobody had reviewed work as described. The report has one statement its own table contradicts and several that the last commits made outdated. They should be corrected before the handover.

Reviewed: `7de0878`, in a clean clone, with Node 22.24, npm and Chromium through Playwright. Plants and edits were made in copies of that clone. Not tried: any other browser, a TLS proxy, Node 24.

## 1. "Done means"

| Item | Verdict | What I did |
|---|---|---|
| One command installs, runs, tests | **Met** | `npm install` 1.6 s, `npm test` 44 s, "All passed", nothing skipped, clone still clean in git. `npm start` and all three examples served their page |
| Trace, by definition and search | **Met** | All 11 steps followed by text search in the source, and each led to the next. `"ticketing"` at step 4 also finds `Sqlite.migrate(~context=…)`, which is harmless |
| Domain tests without server, DOM, database | **Met** | `npm run test:domain` with a hook that lists every module loaded: no `node:http`, no `node:sqlite`, nothing of `kit/server` or a context's server, and `document` is undefined |
| No server code in the bundle, proven | **Met, for modules** | Naming `KitServer.Password` in a shared module does not compile. With the dependency added it compiles and bundles, and `npm run check` ends with 1: it names the dependency and `kit/server/src/Password.res.mjs` in the bundle |
| Concurrent SSR requests share nothing, proven | **Met** | I shared each answer for 2 ms by question, regardless of the person. Six tests failed, among them the 400 page loads and the streams. Without the plant all pass |
| README under 10 minutes, short `AGENTS.md` | **Met, narrowly** | About 2,400 words without the table bars, so near 10 minutes at 240 words a minute. `AGENTS.md` has 812. Nobody has timed it |
| Newcomer test | **Met** | 4a, 5b and 5c have the files read and changed and what went wrong. What the report says of them agrees, but for F9 |
| Honest comparison, and production needs | **Met** | The weak points I found by use are named, except those below |

## 2. Statements to correct

### `fullstack-report.md`

- **F1, false.** "Load on the finished app. The only figures are from a prototype in review 1b". The table at the top gives figures for the finished chat: 200 pages, 43 ms, 1.5 MB. *Correction:* the desk has not been measured under load; the chat has, once, on one machine. I measured 31 to 58 ms and 1.3 MB for 200 streams, which agrees with the table.
- **F2, outdated.** "Its nine minor findings are answered in the commit that carries this sentence, which nobody else has checked." That commit is `5a138de`. Three more followed: the chat, the shared action of the ticket screen, and `npm run dev`. This audit is the first review of those three. It did not repeat the nine findings.
- **F3, outdated.** "It was written before the final audit" and "The final audit has not been run".
- **F4, outdated.** "There were 12 reviews": 13 with this one.
- **F5, outdated.** "both small apps served a page there": there are three.
- **F6, inconsistent.** `examples/chat`, 536 lines, counts its CSS and not its Vite file. Every other row does the opposite. Counted alike it is 500. `contexts/ticketing` is 1,405, not 1,406.
- **F7, incomplete.** "Faked" describes the example data of the desk and the poll. The chat also writes three messages, as Ada, Ben and Cleo, into an empty database.
- **F8, not supported by the repository.** "Scaling was discussed and put off" has no trace in the decision log or the design. "33 of 33" is the builder's own count. The log repeats it, and no list of the faults or run is kept.
- **F9, small.** Newcomer 2 read three files of the kit, not two: `Live`, `Server` and `Sqlite`.

### `fullstack/README.md`

- **F10, too wide.** On `npm run dev`: "When its script or style has changed it says so." Only a page that asks the server something does, since it learns of it by its stream. `/sign-in` of the desk and `/join` of the chat say nothing, and those are the first pages somebody styles.
- **F11, missing.** `npm run dev` has to be started again after a package is added (M1), and `npm run build` and `npm test` fail beside it (M3).

### `fullstack/AGENTS.md`

- **F12, missing.** `npm run dev` is not under "Commands". No false statement found. I tried the one about the PPX and `.resi`: `End_of_file`, as it says.

### Outside the three files

- **F13.** `fullstack.md`, "Scope": "One correction to Xote was needed". There are two, as the same document says further down.

## 3. The commits nobody had reviewed

### The chat, as three people

| Tried | Result |
|---|---|
| Live | A message was on another screen after 28 and 45 ms. HTML in it is shown as text |
| Order | Three people sent ten each at the same time: the same order for all, and each person's own order kept |
| Rooms | A message in `#random` never reached somebody in `#general`. An unknown room is a 404 |
| Restart | Messages and sign-ins kept, and open pages came back without a reload |
| Lost connection | Said so, text back in the field, recovered by itself, both with the server stopped and with the browser offline. See M4 and M5 |
| Impersonation | A second "Ada" sees the first one's messages as her own. The join page says "There is no password: anybody can use any name." The README, `Message.res` and `People.res` say it too. **Honest** |

### One action for a ticket's buttons

With each command held back: "Assign to me", "Change priority", "Close ticket" went out in that order and all succeeded, also on a second agent's screen. The reply overtakes them, as the decision log says. When another agent had closed the ticket meanwhile, both waiting commands were refused, the page showed the server's state, and "This ticket has been closed." appeared. With separate actions put back, "commands of different buttons arrive in the order of the clicks" fails.

### `npm run dev`, for the desk, the chat and the guestbook

| Tried | Result |
|---|---|
| Start | About 1 s, one server start |
| Edit a style, a screen, the server | One restart each, after 0.5 to 0.7 s, and the new version was served. A page with a stream says "A new version is out", and does not after a change of the server only. Typed text stays |
| Type error, syntax error | File and line shown, the old server goes on, and it recovers after the correction |
| A server that throws at the start | Its stack is shown, the address is dead, and the next good change brings it back |
| Six quick edits | One restart |
| Ctrl-C, and SIGTERM to the script alone | No process left, port free |
| Not installed, unknown example, new package not renamed or not linked, first compile fails | A clear message each, exit code 1 |

## 4. Xote's `src/` and the root tests

Against `origin/main` (`7e4fd04`) the branch changes one file in `src/`, `Hydration.res`, in `8a44d82` and `6861685`. Both are in the report, described correctly, each with its test. One line of `docs/agents/reactivity.md` differs. **Nothing is left out.**

The root suite does what the report says, on this branch and on an untouched `main`: `npm test` stops at `tests/AsyncTests`, 76 passed and 1 failed, the test it names. Run one by one, the others pass on both: `Tests` (265 here, 263 on `main`), `JSXRuntime`, `DevMode`, `test:exports`, `test:boundary`. CI does not run `AsyncTests`.

## 5. Findings

### Blocking

None.

### Minor

**M1. `npm run dev` goes deaf without ending.** Start it, then add a package to `rescript.json` before `npm install`, which is the order of steps 3 and 4 in "Start your own app". ReScript's watcher prints an error and exits. `dev.mjs` goes on, the page is still served, and every later edit is ignored, also after the file is put right. A second `npm run dev` beside the first also has no watcher, since ReScript allows one per directory. It lives off the first one's, so it should go deaf when that stops (not tried). End with a message when a watcher exits.

**M2. A new package is not noticed while `npm run dev` runs.** It lists the directories once, at the start. One sentence is enough.

**M3. `npm run build` fails beside `npm run dev`**, so `npm test` does too: "Found another Vite build process for this project". The message is clear; the README does not prepare for it.

**M4. The chat can refuse to send without a word.** Send two messages of 300 characters while the connection is lost. Both come back into the field as one text of 601, because `setValue` is not held by `maxLength`. Enter and "Send" then do nothing: no request, and the page still shows "The server did not reply". The comment in `RoomScreen.res`, "The field takes no text that is too long", is wrong here. Show `words(error)`.

**M5. A lost reply leads to the same message twice.** Let the server store a message and drop the reply. The message is in the list by way of the stream and also back in the field. Enter sends it under a new id, and everybody has it twice. The page does say "check before you repeat it". `takeBack` could leave out what is already in `page.data`, by the id the design has for this.

**M6. A NUL cuts a message.** `abc\0def`, sent by hand, is "done" and shown as `abc`. The desk refuses this since 3a-6; `Message.check` does not.

**M7. The chat's and the poll's codecs miss a check they seem to have.** Their `rescript.json` makes warning 9 an error, but no file turns the warning on. I left `hasOlder` out of the pattern in `Api.latest` and it compiled. The desk's codec files have `@@warning("+9")`. These are the apps people are told to copy or read.

**M8. "Show older" and changing rooms drop a half-typed message.** The decision log says so (entry 60); the README and the report do not.
