# Newcomer log: a lunch poll

The task, as given:

> Build a NEW small app with the kit, in `fullstack/examples/lunch/`: a **lunch poll**. People sign in with a name and password (seed three people). Anyone signed in can propose a place for today and vote for one place; voting again moves the vote; the person who proposed a place can withdraw it only while it has no votes from others. The page shows the places with their counts, my own vote is marked, and everybody's page updates without a reload. Data must survive a restart. Voting should feel instant. Include tests, a way to run it with one command, and try it in a real browser with two people (Playwright with Chromium is preinstalled globally: `require('playwright')` works, don't install it).
>
> Commit your work locally at the end. Stop any server you start.
>
> While you work, keep an honest log: (1) every file you read, in order, and which ones turned out unnecessary; (2) the files you wrote with line counts, marking which lines felt like boilerplate the kit should have done for you; (3) each time something didn't work the first time: what you tried, what message you got (compiler, check, test, runtime or none), how you found the cause; (4) what was missing, wrong or confusing in documentation, API or names; (5) what you had to guess, and what you copied without understanding. Write these lists plus whether the app fully works, with this task text at the top, to this file. Be specific and don't be polite.

## Does it work?

Yes, everything in the task works.

- `npm run lunch` builds and serves it. `npm run lunch:test` runs its 12 tests: 4 for rules and codecs, 3 for the store on SQLite in memory, 5 for the whole app, 4 of which are in Chromium. `npm test` runs them with everything else and passes.
- Two people in Chromium: propose, vote, move the vote, withdraw, a refused duplicate, and a restart of the server on the same data.
- A vote shows while its command is held back on the network. A second click during that time counts too. A vote for a place that was withdrawn meanwhile is taken back, with the reason.
- I also ran `npm run lunch` by hand with a wide and a phone-sized window and looked at screenshots.

Not tested: midnight in an open page (the store's test covers the change of day, the page does not), a lost connection during a vote, and three quick clicks A, B, A.

Known gap: after midnight an open page keeps showing yesterday's poll until somebody sends a command. The kit has no way to say "the answer has changed" outside a command.

## 1. What I read, in order

I read in large batches before writing anything, so "unnecessary" is judged afterwards.

| | File | Needed? |
| --- | --- | --- |
| 1 | `AGENTS.md` (root) | Yes, "Using Xote in an app" |
| 2 | `fullstack/README.md` | Half. "Start your own app", the concepts and "Limits" yes. The ticket trace and "How to add…" no |
| 3 | `fullstack/AGENTS.md` | Yes, rules 3 to 10 most of all |
| 4 | `package.json`, `rescript.json`, `.gitignore` | The first two, because I had to edit them |
| 5 | `examples/minimal/*`, every file | Yes. The best documentation there is |
| 6 | `kit/README.md` | No, the `.resi` files say it better |
| 7 | `scripts/check-boundaries.mjs`, `scripts/test.mjs` | Yes, but only because both have hard-coded lists of files |
| 8 | `contexts/accounts/server`: `AccountsStore`, `Password`, `Service` | Yes. The only place that shows sign-in |
| 9 | `contexts/accounts/shared`: `SignIn`, `Api`; also `User`, `UserCodec` and the tests | The first one. The others no |
| 10 | `app/server/src`: `Main`, `Seed`, `Wiring` | `Main` and `Seed` |
| 11 | `app/ui/src`: `App`, `Main`, `Shell`, `app.css`, and `vite.config.mjs` | `App` for `signIn`, `Shell` for the texts of `status`, `vite.config.mjs` for `style`. Not `app.css` |
| 12 | `contexts/ticketing/server/src`: `Service`, `TicketStore` | `TicketStore`, for how to write SQL and a transaction |
| 13 | `contexts/ticketing/shared/src/Api.res`, `rescript.json` | `rescript.json`, for `dev-dependencies` |
| 14 | `Server.resi`, `Sqlite.resi`, `Session.res`, `vite.mjs` | Yes |
| 15 | `Page.resi`, `Needs.resi`, `Screen.resi`, `Outcome.resi` | Yes |
| 16 | `Page.res` | Yes. I needed the source to learn in what order a reply, its state and `onDone` happen |
| 17 | `Codec`, `Action`, `App`, `Commands`, `Denied`, `Query`, `Outcome.res` | `Action` and `App`. The rest was clear from the example |
| 18 | `Test.res`, `kit/shared/rescript.json` | The first |
| 19 | `TicketForm.res`, `TicketDetail.res` | For ideas about focus and `isLive`. An example may not use any of it |
| 20 | `tests/harness.mjs` | Yes, `startServer` is good |
| 21 | `Web.res`, `Location.res`, `Connection.res`, `NewTicket.res` | `Connection.res`. `NewTicket` no |
| 22 | `tests/boundaries_test.mjs`, `tests/browser_test.mjs`, the beginning and the guestbook's test | The second, for the way to hold a command |
| 23 | `TicketList.res`, and `View.For` in `src/View.resi` | Yes, and neither answered my question. See 4 |

About 45 files for an app of 14 source and configuration files.

## 2. What I wrote

| File | Lines | Boilerplate |
| --- | --- | --- |
| `shared/src/Poll.res` | 50 | None. The rules |
| `shared/src/Api.res` | 104 | **About 85.** Codecs by hand |
| `shared/src/PollScreen.res` | 190 | **About 45**: 4 DOM externals, 7 lines of status texts, `isLive`, and 38 lines of `makeVoting` with its comment and type |
| `shared/src/SignIn.res` | 20 | **20.** `Accounts.SignIn` with "email" replaced |
| `shared/src/App.res` | 10 | None |
| `shared/src/Main.res` | 3 | 3 |
| `shared/src/lunch.css` | 30 | A few, such as `[hidden]` and `.screen:focus` |
| `shared/vite.config.mjs` | 7 | 7 |
| `shared/rescript.json`, `package.json` | 16 + 6 | 22 |
| `server/src/Password.res` | 17 | **17.** A byte-for-byte copy of the one in Accounts |
| `server/src/People.res` | 69 | **About 35**: the timing-safe `signIn`, `signOut` and `session`. The table and the seeds are mine |
| `server/src/PollStore.res` | 87 | About 20, for turning a row into a record |
| `server/src/Main.res` | 29 | 1, `PollStore.migrate(db)` |
| `server/rescript.json`, `package.json` | 14 + 6 | 20 |
| `shared/tests/Poll_test.res` | 47 | None |
| `server/tests/PollStore_test.res` | 64 | None |
| `test.mjs` | 140 | About 25: signing in, `holdCommands` and polling, all of which `tests/` has and does not export for another app |

909 lines, of which about 300 are ceremony. About 190 of those are codecs, sign-in and passwords.

I also had to edit **five** existing files to add one app: `workspaces` and `scripts` in `package.json`, `rescript.json`, `package-lock.json` through `npm install`, `domainModules` in `check-boundaries.mjs`, and three lists in `test.mjs`. I added one line to `fullstack/AGENTS.md` for the new commands.

## 3. What did not work the first time

Next to nothing. This list is short because it is true, and because I had read the kit's source before I wrote anything.

- **Compiler, check, tests:** the app compiled at the first try, and all 12 tests passed at their first run. The boundary check passed too.
- **A test of mine was wrong before I ran it.** I had a line that used a variable before it was declared. I saw it on reading and removed it.
- **Runtime, only noise:** Chromium logs `Failed to load resource: 422` for every command that a rule refuses. The pitfalls in `AGENTS.md` say so. It still looks like a bug in the console.
- **Runtime, only noise:** the server prints Node's `ExperimentalWarning: SQLite` at every start. The tests hide it with `--no-warnings`. `npm start` and `npm run example` do not.

What would have failed without a message, had I not read `Page.res`:

- `run` during `Sending` does nothing, silently. The obvious vote button, `action.run(Vote(id), ~assume=…)`, loses the second of two quick clicks. One action per row does not solve it: clicking A, B, A loses the last one. No message, no warning, and a test with a fast server does not notice.
- An `Outcome` inside a row goes when the row goes. "That place was withdrawn" would never be seen, since the reply that refuses the vote also removes the row.

A mistake in how I cleaned up: I stopped my hand-started server with `pkill -f` on the relative path `examples/lunch/server/src/Main.res.mjs`, not by its process id. Other clones, `newcomer1` and `newcomer2`, are beside mine. A server with the same relative path in one of them would have been stopped too. I did not look first, so I cannot rule it out.

## 4. Missing, wrong or confusing

**API**

1. **There is no sign-in in the kit, and the example may not borrow one.** `Session` does cookies and nothing else. Name and password means writing `Password.res`, a form, two routes, a table and the trick with the hash of nobody. The boundary check forbids an example to use `accounts`, so the only way is to copy security code. That is the worst thing to have people copy. `KitServer.Password` with `hash` and `matches` would be the minimum. A `Session.withPassword(~store, ~find)` that returns the session and its routes would be right.
2. **"The last click wins" is not possible with `Page.action`.** The kit's promise is that things feel instant, and `~assume` keeps it for one click. For votes, stars, checkboxes and sliders the person clicks again before the reply. I wrote an overlay and an effect that sends what was clicked last, and with them did not use `~assume` at all. `run(~whenBusy=#replace)`, or an action that keeps the latest, belongs in the kit.
3. **That workaround breaks rule 9**, "Do not start one from a computed or an effect". The only hook for "settled, whatever came of it" is an effect on `state`, since `onDone` skips refusals. The rule gives no reason, so I could not tell whether my case is dangerous. It works.
4. **Codecs.** 85 lines for one record in a record, one variant and one list of errors. `encode` and `decode` name each field twice, and an integer is `Int.toFloat` one way and `Float.toInt` the other. There is `Codec.named` for variants without contents, and nothing for records, integers, booleans or variants with contents. `Codec.int` alone would help.
5. **Nothing tells open pages of a change that is not a command**, so not the change of the day either. The limit is documented. For "today's" anything it is a hole.
6. **Every app has to write the `isLive` signal** and its `View.onMount`, or its buttons do nothing until hydration. The guestbook has it, the desk has it in `TicketForm.Button`, and now I have it. The same goes for `preventDefault` and `value`.
7. **Every app words `page.status` itself**, although `Outcome` words the problems of commands. An app that forgets it shows nothing at all when the server is away. The guestbook forgets it.

**Documentation**

8. **"Copy `examples/minimal`" is a quarter of the instructions.** Nobody says that you then edit `workspaces`, the root `rescript.json`, the `build` script and `domainModules`, and run `npm install` so that the workspace is linked. I found all of it by searching for `guestbook`. "A context" gets a sentence about the root `rescript.json`; an app gets none, and neither mentions `workspaces`.
9. **Leaving a module out of `domainModules` gives no message.** It is just not checked. The same goes for tests in `examples/*/…/tests`: `npm test` does not find them and says nothing.
10. **Nothing between the guestbook and the desk.** The guestbook has no sign-in, no storage and no `~assume`. The next step up is six packages, two contexts and `actingAs`. Most apps are in between.
11. **When a row of `View.For` with a `by` is rendered again is not said** where one looks, in `View.For` or the kit's rules. If an item keeps its key and its contents change, does the row update, is it rebuilt, or neither? Rule 7 and the "Limits" hint at rebuilding. `TicketDetail` avoids the question with positions. I made the list one of ids and let each row read its own place.
12. `AGENTS.md` says to use `TicketForm.Field`, `Choice` and `Button`. It is a rule for the desk that reads like a rule for the kit. Which of the eleven rules hold for a new app is for the reader to work out.
13. "A context" means a bounded context, the `context` in `Kit.Commands.t`, the `~context` of `Sqlite.migrate` and the `Server.context` value. The first two have to match in nothing but spirit. I called mine "lunch" and "people" and hoped.

**Names**

14. `Server.commands` and `Kit.Commands.t` and `Api.commands`, `Server.answer` and `Kit.Answers`: in `Server.commands(Api.commands, …)` it takes a moment to see which one does what.
15. `Outcome` does not say that it shows errors only. `Done` shows nothing.
16. `Ok` from a sign-in means "something changed, wake every page", which signing in does not do for a poll. For routes, `Ok` and `Error` hold the same type and mean "wake" and "do not wake".

**What was good:** `Server.start` with one record, `Sqlite.migrate`, `startServer` in the harness, checks and reads in one `transaction`, and that I wrote no line about streams, reloading or other people's screens.

## 5. Guesses, and what I copied without understanding

Guessed:

- That a context may be given twice for one database under any name, as long as `~context` differs.
- That setting `wanted` and calling `run` inside an effect is safe. `run` reads its state with `peek`, so it should not loop, and it does not.
- That the state of an action and the new answers are written in one batch, so that the vote does not flicker. `Page.res` does it. No `.resi` promises it.
- That SQLite's `count(*)` arrives as `JSON.Number`.
- That "today" is the day of the server's clock.
- That others should not learn who voted for what. The browser gets counts and its own vote only.
- That voting for the place that has my vote already does nothing. The task has no way to take a vote back.

Copied without looking further:

- `Password.res`, whole. I can read it. I did not check whether the parameters of `scrypt` are good ones, and copying it is exactly what one should not do.
- `"ppx-flags": ["xote-ppx/ppx/ppx"]`, where Xote's own documentation says `xote/ppx/ppx`. I did not find out why they differ.
- `"warnings": {"error": "+8+9"}`. The README explains 9. Nothing explains 8.
- `{ "dir": "src", "public": [] }` for the server, from the guestbook.
