# Review 4a: a newcomer adds ticket priority

## The task, as given

> The repository is at /tmp/claude-0/s/887945427632/scratchpad/newcomer1/xote. It contains a support desk app in `fullstack/`. Work only inside that directory.
>
> Task: add **ticket priority** to the support desk: low, normal or high. A customer picks it when opening a ticket; an agent can change it later; it is stored; it is shown on the list and the detail screen; the list can be filtered by it. Tickets that already exist in somebody's database must keep working. Include tests in the style of the project, and make sure the project's test command passes. Try the feature in a real browser too (Playwright with Chromium is preinstalled globally: `require('playwright')` works, don't install it).
>
> Commit your work locally at the end. Stop any server you start.
>
> While you work, keep an honest log for your final answer: (1) every file you read, in order, and which ones turned out unnecessary; (2) every file you changed; (3) each time something didn't work the first time: what you tried, what message you got (compiler, check, test or none), how you found the cause; (4) anything that was missing, wrong or confusing in the documentation or the code; (5) what you had to guess. Report these five lists plus whether the feature fully works. Be specific and don't be polite.

## The report

**The feature fully works.** Committed locally as `f1d6b8d`, not pushed. `npm test` ended with "All passed", browser tests included. Only two Markdown files changed after that run. All servers I started are stopped.

**How it behaves**
- The customer picks low, normal or high on the new-ticket form; normal is the default.
- An agent changes it on the detail screen. Other open screens update live.
- It shows on the list and the detail screen. The list filters by it with `?priority=high`.

I also checked it in Chromium against a database file made by the original build. Its old tickets show as Normal and can be changed.

**A bug that was already there:** searching from a freshly loaded `/tickets` did nothing. I reproduced this on the original code. My extra filter would have spread it to more addresses, so I fixed it in the ticket list. The cause is in Xote itself and is still there (see list 4).

All paths below are under `/tmp/claude-0/s/887945427632/scratchpad/newcomer1/xote/fullstack/` unless they start with `../`.

## 1. Files read, in order

I read these in large batches, so the order within a batch is only the order printed.

1. `../AGENTS.md`: mostly unnecessary. Only the note about `attrs=[…]` helped.
2. `README.md`: necessary. "A field of something stored" is the recipe for this task.
3. `package.json`: barely needed.
4. `AGENTS.md`: necessary.
5. `contexts/ticketing/shared/rescript.json`: unnecessary.
6. In `contexts/ticketing/shared/src/`:
   - Necessary: `Ticket`, `TicketCodec`, `NewTicket`, `TicketForm`, `TicketText`, `TicketUrl`, `TicketDetail`, `TicketList`
   - Unnecessary: `Api.res`
7. In `contexts/ticketing/server/src/`: `Service.res` (unnecessary; it needed no change, as the README promises) and `TicketStore.res` (necessary).
8. `Ticket_test.res`, `TicketCodec_test.res`, `TicketStore_test.res`: necessary.
9. `app/server/src/Seed.res`: necessary. `app/ui/src/app.css`: necessary.
10. `scripts/test.mjs`: unnecessary.
11. `tests/server_test.mjs`: necessary. `tests/harness.mjs`: useful.
12. `kit/shared/src/Codec.res`: confirmed how `named` works.
13. `tests/browser_test.mjs`: necessary, for style and helpers.
14. `.npmrc`, `.gitignore`: unnecessary.
15. `kit/server/src/Sqlite.res` and `.resi`: useful for the migration test.
16. `kit/shared/src/Page.resi`, `Page.res`, `kit/testing/src/Test.res`, `app/server/src/Main.res`: unnecessary in hindsight.
17. `../src/RuntimeAttr.res`, and a search of `../src/XoteJSX.res`: needed because `<option>` has no `selected` prop.
18. `kit/shared/src/Reuse.res`: unnecessary.
19. `../src/Hydration.res` (large parts), a few lines of `../src/View.res`, and `kit/shared/src/Outcome.res`: needed only for the search bug and one CSS rule.

I never opened `kit/README.md`, `docs/agents/*` (only searched), `docs/proposals/fullstack.md` or `scripts/check-boundaries.mjs` (only searched).

## 2. Files changed (18)

- **`contexts/ticketing/shared/src/`**
  - `Ticket.res`: type, command, rule, error, filter
  - `TicketCodec.res`, `TicketText.res`, `TicketUrl.res`
  - `TicketForm.res`: new `PriorityChoice`
  - `NewTicket.res`
  - `TicketDetail.res`: new `ChangePriority`
  - `TicketList.res`: filter, badge, and the search fix
- **`contexts/ticketing/server/src/TicketStore.res`**: migration, both halves of the write, row reader, `WHERE`
- **`app/server/src/Seed.res`**: t1 is high, t4 is low
- **`app/ui/src/app.css`**
- **Tests**: `Ticket_test.res`, `TicketCodec_test.res`, `TicketStore_test.res` (includes a migration from the old schema), `tests/server_test.mjs`, `tests/browser_test.mjs`
- **Docs**
  - `README.md`: how to filter by a new field
  - `AGENTS.md`: the `View.null()` pitfall

## 3. What did not work the first time

1. **Compiler, expected.** After changing the sources I got `Some required record fields are missing: priority` in `Ticket_test.res`. A clear message. The non-test ticketing code before it compiled first time.
2. **Tests, `server_test.mjs`.** Two failures.
   - One got `{denied: {failed: 'e234c578'}}` instead of `{refused: 'customersOnly'}`. The other was `Cannot read properties of undefined (reading 'map')`.
   - The tests hand-write commands and filters as JSON, and mine now need a priority. I knew the cause from having read the file. Neither message points to it: the reason goes to a log array that the test does not print.
3. **Test, browser.** My test asserted that the console had no errors, but got `Failed to load resource: … 422`. Every refused command makes Chromium print that. It is not a bug, so my test now ignores that one line.
4. **No failing test; only console warnings.** My own script printed `[Xote Hydration] Missing DOM element for Element node`.
   - The warning names no element or component. I counted warnings per page against the original build: 2 before, 3 with my change, all on the list. Then I read `Hydration.res`.
   - `View.null()` is an empty text node. The browser creates no node for it, so hydration skips a real element in its place. The search field's ref then stays empty and submitting does nothing.
   - The existing search test passes because it only searches after clicking filter links, or without a script.
5. **Test, browser.** My new search test hit a 30 s timeout waiting for a link. An earlier test closes that ticket on the shared server. The message gave no hint. I gave the test its own server.
6. **Screenshots only.** The two badges touched, and customers saw an empty gap above "Close ticket". One gap was already there and my row added a second. Both are fixed in CSS.

## 4. Missing, wrong or confusing

- **Bug in Xote:** `../src/Hydration.res`, case `View.Text(_)`, always advances one node, even for empty text. Any `View.null()` before a sibling breaks handlers and refs after a page load. I worked around it in `TicketList.Search` and did not touch Xote. Nothing in the docs I read or searched warned about it, and the test suite never fails on hydration warnings.
- **The "A field of something stored" recipe was incomplete.** It never mentioned:
  - filters
  - the `WHERE` clause
  - `TicketUrl`
  - hidden fields in the search form
  - the hand-written JSON in `server_test.mjs`
- **Nothing helps with a `<select>`.** Rule 8 in `AGENTS.md` says to use `TicketForm.Field`, which only does text. The one existing select reads its value through a ref, and no rule says that this is the approved way.
- **Xote's JSX has no `selected` prop.** `("selected", Some(""))` through `attrs` works. `selected` is also missing from Xote's list of boolean attributes, so `"false"` would presumably still select the option.
- **The existing "Assign to" select has a hazard.** It lists only the other agents, so an option can disappear while somebody is choosing, and the browser then picks a different one. I avoided that pattern for priority and left Assign alone.
- **`AlreadyAssigned` style errors cost a round trip.** The browser already knows the answer, but the button still sends the command.

## 5. What I had to guess

- Only agents can change a priority, customers cannot, and nobody can on a closed ticket.
- Setting the priority it already has is refused with a message, like `AlreadyAssigned`.
- Changing the priority updates `updatedAt`, so the ticket moves to the top of the list. Assigning does the same.
- The list is not sorted by priority.
- Existing tickets become normal, and normal is the default on the form.
- Customers get the filter too.
- An unknown value such as `?priority=urgent` shows everything, as an unknown status does.
- Sending the same "open ticket" command again ignores the priority, because an agent may have changed it in between. The drawback: if the first reply was lost and the customer changes only the priority before retrying, the first choice stays and nothing tells them.
