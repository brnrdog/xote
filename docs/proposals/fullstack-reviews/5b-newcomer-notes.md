# Review 5b: a newcomer adds internal notes

## The task, as given

> The repository is at /tmp/claude-0/s/887945427632/scratchpad/newcomer2/xote. It contains a support desk app in `fullstack/`. Work only inside that directory.
>
> Task: add **internal notes** to the support desk. An agent can write a note on a ticket that only agents can see; a customer must never receive it in any form. Notes are stored, shown on the detail screen among the messages and clearly marked, and appear for other agents without a reload. Existing databases must keep working. Include tests in the style of the project, and make sure the project's test command passes. Try the feature in a real browser too (Playwright with Chromium is preinstalled globally: `require('playwright')` works, don't install it).
>
> Commit your work locally at the end. Stop any server you start.
>
> While you work, keep an honest log for your final answer: (1) every file you read, in order, and which ones turned out unnecessary; (2) every file you changed; (3) each time something didn't work the first time: what you tried, what message you got (compiler, check, test or none), how you found the cause; (4) anything that was missing, wrong or confusing in the documentation or the code; (5) what you had to guess. Write these five lists plus whether the feature fully works, with this task text at the top, to /home/user/xote/docs/proposals/fullstack-reviews/5b-newcomer-notes.md (the only file you may write outside your directory; don't commit there). Be specific and don't be polite. Reply with a summary under 250 words.

## Does it work?

**Yes.** Committed locally as `9aa7728`, not pushed. `npm test` ends with "All passed", browser tests included.

How it is built: a note is a message with `visibility: Internal`, added by a new command `AddNote`. `Ticket.seenBy(ticket, actor)` removes notes for a customer, and `Service.res` answers the ticket query with nothing else.

What was checked:

- **Leaks.** A server test looks for the note in Carl's page, his command's reply, his live stream and his list. It also checks that his answers are identical before and after the note, so the time of the last change does not give it away.
- **That the tests can fail.** I made `seenBy` keep the notes. Four tests failed: two on the rules, one on the server, one in the browser.
- **An existing database.** I made one with the build before my change, by replying through the browser, then started the new build on it. The old messages were there, a note could be added and survived a reload, and Carl did not see it.
- **By eye.** Screenshots of Ada's and Carl's screens. Ada's is not wider than 320 pixels.

One trace remains. After every successful command, the kit sends every open screen its answers again, with a higher revision number. So a customer who watches the network can tell that somebody did something somewhere, but not what or on which ticket. That was so before notes.

## 1. Files read, in order

I read in large batches, so the order within a batch is the order printed. Paths are under `fullstack/` unless they start with `../`.

1. `../AGENTS.md`: unnecessary. It is about Xote itself and says nothing about `fullstack/`.
2. `AGENTS.md`: necessary.
3. `README.md`: necessary, mostly "How to add…".
4. `package.json`, `scripts/test.mjs`: barely needed.
5. `contexts/ticketing/shared/src/`:
   - Necessary: `Ticket.res`, `TicketCodec.res`, `TicketDetail.res`, `TicketText.res`, `Api.res`
   - Read, not changed: `TicketForm.res`
6. `contexts/ticketing/server/src/`: `Service.res`, `TicketStore.res`. Both necessary.
7. `contexts/ticketing/shared/tests/Ticket_test.res`, `TicketCodec_test.res`, and `contexts/ticketing/server/tests/TicketStore_test.res`: necessary.
8. `app/server/src/`: `Seed.res` necessary. `Main.res` and `Wiring.res` unnecessary.
9. `app/ui/src/app.css`: necessary.
10. `tests/harness.mjs`, `tests/server_test.mjs`, `tests/browser_test.mjs`: necessary.
11. `../docs/agents/development.md`, first 60 lines: unnecessary.
12. `kit/server/src/Live.res`, `kit/server/src/Server.res`: only to find out what a customer's stream receives after a note. Not needed to build the feature, needed to answer "in any form".
13. `contexts/ticketing/shared/rescript.json`: unnecessary.
14. `contexts/ticketing/shared/src/TicketList.res`, first 60 lines: unnecessary.
15. `contexts/ticketing/shared/src/NewTicket.res`: necessary. It has the only example of showing a form to one role.
16. `kit/server/src/Sqlite.res`: only to confirm how migrations count.
17. `4a-newcomer-priority.md`, first 40 lines, **after the work was done**, for the format of this report. It says that `Service.res` needed no change for priority. It did for notes.

## 2. Files changed

- `contexts/ticketing/shared/src/Ticket.res`: `visibility`, `seenBy`, `AddNote`, `NoteText`, `noteProblems`
- `contexts/ticketing/shared/src/TicketCodec.res`
- `contexts/ticketing/shared/src/TicketDetail.res`: `ReplyForm` became `MessageForm`, used twice; notes are marked
- `contexts/ticketing/shared/src/TicketText.res`
- `contexts/ticketing/shared/src/Api.res`: a comment
- `contexts/ticketing/server/src/Service.res`: `seenBy` in place of `canSee`
- `contexts/ticketing/server/src/TicketStore.res`: a migration, and the column
- `app/server/src/Seed.res`: the new field
- `app/ui/src/app.css`
- `README.md`: a paragraph, "Something only some may see"
- Tests: `Ticket_test.res`, `TicketCodec_test.res`, `TicketStore_test.res`, `tests/server_test.mjs`, `tests/browser_test.mjs`

## 3. What didn't work the first time

In the app's code, nothing: the first build compiled, and the first `npm test` passed. I had read almost everything before writing a line, so take that as praise for the code being readable, not for the checks: they were never put to work.

Two things around it:

1. **My first check of an old database gave a wrong picture.** I wrote a ticket `t1` with priority `low` into a database with the old tables, and the screen said High. No message. The cause is `Seed.fill`: it decides that a database is empty by looking at *accounts*, of which mine had none, and then stored its own `t1` over mine. The subject and message stayed, the priority did not. I found it by reading `Seed.fill` and `write` again. I threw that check away and made the database with the old build.
2. **A breakage I saw coming, so I have no message for it.** The browser test "two messages of one person…" inserted into `messages` without naming columns. A seventh column breaks that. I fixed it in the same edit.

## 4. Missing, wrong or confusing

1. **Nothing says how to hide a part of something from some people.** This is the biggest gap. `canSee` is all or nothing, and every query had the same answer for everyone allowed to ask. README says "What `encode` leaves out never reaches a browser", which points the wrong way here: `encode` does not know who is asking. Rule 10 says to check "what this actor may see" and stops there. I added a paragraph.
2. **The compiler does not protect a secret.** `store.find` returns a `Ticket.t` with notes and the query takes a `Ticket.t`. Had I forgotten `seenBy`, it would have compiled, every existing test would have passed, and notes would have gone to customers. Two types, stored and seen, would make it an error. I did not do that: it means a second record and more code in each codec and store. A project that cares should consider it.
3. **`updatedAt` is a side channel and nothing warns of it.** Every other command that changes a ticket sets it, so copying `Reply` is the obvious thing to do. It is sent to customers and orders their list.
4. **Rule 6 seems to forbid the right solution.** "Forms go outside conditions", and "use `hidden`". Taken literally, the customer's page would contain a hidden note form. A condition on who is signed in is fine, because the page reloads when that changes. Only a comment in `NewTicket.res` says so. The rule should.
5. **The recipe for a stored field fits `tickets` only.** "The column in both halves of the `INSERT`": the `INSERT` for `messages` had one half, bare `VALUES (?, …)` with no column names. It does now.
6. **The `.mjs` tests also contain SQL.** README warns only that they write commands as JSON.
7. **"Fills an empty database only" is not quite true.** It fills one without *agents*, and overwrites tickets `t1` to `t4` there. See list 3.
8. **Nothing says how to try a change by hand with two people.** `tests/harness.mjs` has just what is needed, `startServer` and `signIn`, and neither guide mentions it for that.
9. **The browser test cannot see everything Carl receives.** I collect his responses, but Playwright gives a stream's text only when the stream ends. The claim about the stream rests on the server test.

## 5. What I had to guess

1. **No notes on a closed ticket**, as with every other command. A real support desk may well want them.
2. **A note does not move the ticket up in the agents' list** and does not change its time. That is the price of not giving it away. Agents would need a second time of their own.
3. **The agents' list does not show that a ticket has notes.**
4. A customer who sends `addNote` by hand is told `agentsOnly`, as with assigning. That tells them that notes exist, as does the script, which everybody gets.
5. Notes cannot be edited or deleted, like messages.
6. The same limit on length as a reply.
7. Two separate forms, not one with a checkbox, so that a note is harder to send as a reply by mistake.
8. The words: "Internal note", "Add note", "Internal note: only agents see this".
