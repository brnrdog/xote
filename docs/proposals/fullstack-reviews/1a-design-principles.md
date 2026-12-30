# Review 1a: the three designs against the principles

Reviewed: `docs/proposals/fullstack.md` (815 lines, uncommitted, on top of `7e4fd04`), with `fullstack-decisions.md` entries 1 to 8. Method: reading the document and `src/`. Nothing was built or run, so every statement about behaviour below comes from source, and is marked where running it would settle it. References without a file name are to `fullstack.md`.

## Verdict

**Pick C, standing questions**, after fixing findings 1 to 6. It is the only one whose central idea removes a class of work (deciding what is stale) instead of relocating it, and the only one that does not keep a client store. Its cost is honest and easy to state. None of the blocking findings is a reason to change design; each is a hole in C as written.

A is a sound fallback if measured cost rules C out. B is wrong for this application.

## Blocking, for C

### 1. A push destroys DOM the user is using, in two ways the document does not admit

The stream sends a full, newly decoded set of answers after every command by anyone (619, 691).

- **Keyed lists.** `View.For` keeps a row only if the item is the same object: `~sameIdentity=(previous, next) => previous === next` (`src/RuntimeRender.res:755`). Otherwise it removes the element and builds it again (`:335-344`). Decoded answers are always new objects. So every row of every open list is rebuilt on every command, whatever changed. Focus on a row's link, text selection and any state in the row are lost because a stranger replied to another ticket.
- **Conditions.** 653 says to read text from `page.data` and conditions from `select`. Nothing enforces it. `if Signal.get(page.data).x` compiles, works alone, and wipes a half-typed form when a colleague acts. That is a silent mistake of the same kind as A's wrong topic, yet "There is no staleness bug to write" (714) is presented without it, and it is not under "What it does badly".

*Resolve:* the kit keeps identity when it applies answers. At least, `data` is not written when the new value is structurally equal; and array elements equal to the previous ones reuse the old object, or lists get an explicit way to do so. State where drafts live (a signal made outside any condition). Add the remaining trap to "does badly", with a check or a browser test: type in a form and focus a list row, then act from a second session.

### 2. "First load: nothing, the page arrives rendered" is not what Xote does

A hydrated `SignalFragment` is not adopted: "the first pass clears the server's nodes and renders them again" (comment in `src/Hydration.res`, `View.SignalFragment` case; the clearing is `RuntimeRender.res`, `renderFragmentChildren`). Every `if`, `switch` and `View.tracked` lowers to one, and so does `Router.routes`.

A shell that swaps screens must read a signal to choose the current one. Written the obvious way, `{switch Signal.get(current) …}`, the **whole screen** is thrown away and rebuilt at hydration. Text typed before the script ran, focus and selection are lost. The constraints table (29-41) claims to list what shapes the design and omits this. Unproven claim 9 asks only whether the markup is equal, which a rebuild would pass.

*Resolve:* add the constraint, and say how the shell holds the current screen. Keyed lists are adopted (`Hydration.res`, `View.KeyedList` case), so a one-row `View.For` keyed by navigation is a candidate that needs no change to Xote; its row must have one root element. Test that a DOM node inside the screen is the *same node* before and after hydration. Blocks inside a screen are still rebuilt; say so.

### 3. The command handler skips the read rule, so it leaks and may permit too much

The query answers `NotFound` for a ticket the viewer cannot see, "so ids cannot be probed" (503). The command handler (509-514) calls `Ticket.decide` with whatever ticket the id names and never calls `canSee`. In `decide` (445-459) a customer naming someone else's ticket gets `TicketClosed` if it is closed, `AgentsOnly` for `Assign`, and `NoSuchTicket` if there is none. That is the probe the query prevents. For `Reply` and `Close`, whether a stranger may act depends on `replyTo` and `closeBy`, which are not shown. "Authorisation is in two places" (733) describes the gap without noticing it.

*Resolve:* one rule before the others, inside `decide` so it is pure and tested: a ticket the actor cannot see is `NoSuchTicket`. Test every command as a stranger. A has the same hole at 225-243. B passes `mayRead`, but does not say it applies to commands.

### 4. Most outcomes of a command have no defined place

The table (656-665) covers one failure: "Refused command: `action.failure`, the domain's variant". The model produces more:

- `Denied`, the outer result (520), for example a session that expired;
- an unexpected server failure with a request id (130);
- a lost connection, where the command **may have been committed**;
- `Outdated`, given one clause (678);
- the command succeeded but answering the questions again failed;
- **success**. A form has to clear its draft, and "new ticket" has to navigate. `run` has no result shown, and `action` is used but never defined (642).

As written, an optimistic assignment whose request fails disappears with no message. A retried `Open` after a lost response shows `AlreadyExists`, which reads as failure although the ticket exists (483-484). This is question 4 and principle 3, and the slice includes "errors".

*Resolve:* write the `action` type out in full, with one variant for every outcome, including "unknown whether it happened", and one place where each is shown. Say how a view reacts to success.

### 5. The viewer of an open stream is not defined over time

Sessions are "looked up on every request" (129), and a stream is one request that lasts for hours. If the viewer is resolved when it opens, an agent who signs out, or whose role is removed, keeps receiving answers. "Always pass through the same function with the viewer's own session" (625) does not say which moment's session.

The cookie is also shared by tabs. If tab 2 signs in as somebody else, tab 1 shows Ada's name and data while its commands run as Bo. `AssignToMe` peeks `me` once (561-563), so "Assign to me" would send Ada's id with Bo's authority. "Nothing one user loaded can stay behind in memory for the next one" (134) is true of one tab only.

*Resolve:* look the session up again for every push, and end the stream when it is gone. Send the identity the page was rendered for with each command and stream, and refuse a mismatch the way a build mismatch is refused. State both, and test sign-out with a stream open.

### 6. The SSR isolation rule is incomplete (all designs)

"Safe on the server only if set and used with no `await` between" (36) covers reading. It misses subscriptions. `Effect.run` does run during a server render (`src/Effect.res` has no server guard, unlike `Resource`), and `SSR.renderToString` creates no owner (`src/SSR.res` does not mention one), so nothing disposes of such an effect. If it reads `Router.location()`, a process-wide signal, it stays subscribed. The next request's `initSSR` writes that signal (`src/Router.res`, `initSSR`) and **runs request A's closure during request B**, with A's data. Each request adds another. The same holds for any module-level signal. This grows memory without bound, and it is the kind of leak the mission asks to have disproved. A test comparing only concurrent HTML output would pass.

`Page.select` is itself planned as an effect that writes a signal (794), so effects will be common in server renders.

*Resolve:* do not read `Router.location()` in rendered code; give the location to the screen as a value. Or skip effects on the server in the kit. Then test that after N renders a write to the location runs nothing. Confirm by running it: this finding is from source only. If application effects on the server cannot be prevented, it belongs under "Changes to Xote", where "None is needed" (789) is then wrong.

## Minor, for C

7. **"Can show stale data silently: No, within one process" (806) is false.** Only successful *commands* cause new answers. Sign-in, sign-out and any account change by form post are deliberately not commands (133), and `desk.agents` comes from Accounts. A change there reaches nobody unless someone calls `changed()`, which is a thing to forget. A silently dead stream is another case; no heartbeat is mentioned. *Resolve:* correct the cell and say who calls `changed()`.

8. **Ordering is under-specified.** Unsaid: that several commands during one round of answering lead to one further round (otherwise slow answers pile up); that a late command response belongs to the *previous* screen after a navigation and must be dropped; that questions in one set are parallel reads and can disagree until the next push. A wall-clock start (630) also fails if the clock moves back over a restart: every later answer is ignored, silently. *Resolve:* state the rules, and pair the revision with a random process id.

9. **Going back loses the scroll position.** On `popstate` the router sets the location and scrolls at once (`src/Router.res`, `handlePopState`), and `push` scrolls to the top at once. In C the old screen is still showing at that moment and the new one arrives later. "It is a delay and not a flash" (702) understates it. *Resolve:* admit it, or restore after the answers arrive.

10. **An answer nobody registered is found at run time.** `answers` is an array; forgetting `Api.desk` compiles. The same goes for two queries with one name. Dispatch from `/_command` goes by the string `context`. *Resolve:* fail at start-up with a message that names the query, or let a test compare each context's list of queries with its answers.

11. **Errors do not say what to do.** `Codec.decode` returns `option`, so a wrong hand-written codec yields `None` with no path and no field. With every codec written by hand this will be the newcomer's most frequent failure. Nothing says what a failed decode becomes, on either side. *Resolve:* log query name and input at least, name the outcome, and require a round-trip test per codec.

12. **`main` is never shown**, in any design, nor the browser entry. Principle 1 is first, and it is about following references from `main`. The one file that demonstrates it is described in a sentence (127). *Resolve:* add both listings, and the click-to-storage trace with the step where the kit is crossed.

13. **What the shell needs is unanswered.** A header with the user's name needs data on every screen, but only screens have `needs`. If each screen must include `desk` for the shell's sake, that is an implicit rule. *Resolve:* say how shell and screen needs combine, for instance `Needs.both` in the route function.

14. **Lists cannot be authorised in storage.** `list: Ticket.filter => …` (105) carries no viewer, so a customer's list means reading all tickets and applying `canSee` in memory, and paging becomes impossible. The `tickets` answer is elided (507). *Resolve:* put the restriction in the store's request type and show the answer.

15. **`desk` sends the full staff list to customers**, by its type `{me, agents}` (474), only because the rule needs `facts.agents`. *Resolve:* leave it empty for customers, as a stated rule.

16. **"It hides the button when the answer would be no" (593) hides less than it seems.** Assigning a ticket to its present assignee returns `Ok` (455), so "Assign to me" stays after it worked, and pressing it writes, raises the revision and answers every screen again. A handles this case (175). *Resolve:* decide it on purpose.

17. **`factsOf` hides the clock.** `facts.at` is required, and `factsOf(desk)` (565) takes no time. Either the domain reads the clock, against principle 3, or it invents one. *Resolve:* pass `~at`.

18. **The purity of rules is not enforced.** "They import nothing but their context's own types" (77), but `Ticket.res` is in the package that depends on `xote` and the kit, so the compiler lets it use `Signal`, `Page` or `Date`. The check script's list (68-70) does not include this. *Resolve:* add a rule to the check, naming the domain modules explicitly.

19. **Field names are strings**: `Invalid(array<(string, string)>)` (435). A typing error shows no message, silently. *Resolve:* a `field` variant.

20. **`Page.select` and `Computed` are two ways to derive a value.** It also copies a signal in an effect, which `AGENTS.md` tells users not to do. If two effects follow `data` and a `select` of it, one can run while the other value is old. *Resolve:* justify it where it is defined, and check whether finding 1's structural equality removes most of the need.

21. **The questions in a request come from the client.** `/_live` and `/_command` accept any number, and a stream repeats the work after each command. *Resolve:* a limit per request.

22. **The bundle check sees modules, not values.** A secret inlined by a build-time `define` is in no module list. *Resolve:* also search the output for a planted server-only string.

23. **`Codec.unit` (473) does not exist** in `SSRState.Codec`, which has int, float, string, bool, array, option, tuple2, tuple3, dict and make. *Resolve:* say the kit adds it.

24. **"Outdated" loses work.** A command "leaves the form as it is and asks for a reload" (678), and the reload discards the draft. A change to styles alone may also count, depending on what is hashed. *Resolve:* list it under "does badly".

## Are the designs genuinely different?

**B is. A and C are one design with two freshness policies.** They share contract, `Needs`, `Screen`, store, handlers, sessions and the shape of an optimistic edit. C is A with a single topic, "everything", and the refetch folded into the response; the document nearly says so at 695. This is acceptable, since the policy has real consequences, but it should be said openly: it means C can move to A's policy later without rewriting an application, which is C's best answer to its scaling limit.

## The comparison leans towards C

25. **Concept counts are not made the same way.** C's ten (684) leave out viewer, facts, `select`, assumption, revision, build and stream, all of which its text uses; viewer *is* counted for A (279). A's ten in turn omit the denied outcome and the command object. Counted alike, C is around fourteen. "A newcomer meets five" (686) omits `select`, which 653 says is needed to be correct. The table's "10 / 12 / 10" (802) should not be used as an argument.

26. **A is given faults it need not have.** Two round trips (287) is a choice: its server knows the topics and could return the refreshed answers, as C does. "Files touched by a new command" (803) differs because C groups commands into one variant and A does not, which has nothing to do with freshness. A's optimistic edit (263) sets a field by hand although A could call the rule too.

27. **B's code has a hole its text does not mention.** `Assign(person)` (315) takes the whole person from the client, and `decide` (322) checks neither that they exist nor that they are an agent, so a client can write any name into a permanent log. The text says only that such rules "need a second mechanism" (407).

## Code completeness, "assign a ticket"

| | Rule | Contract | Server | Storage | Button | Missing |
|---|---|---|---|---|---|---|
| A | Yes | Yes | Mostly | Type only | Yes | Where `ticket` and `me` come from (`page` is not read), `Api.agents`, failure display |
| B | Partly | Yes | Yes | One signature | Yes | `Projection` and `TicketIndex`, `me`, the agent check |
| C | Yes | Yes | Yes | Yes | Yes | `action` type, `factsOf`, `main`, codecs for `command` and `error`, failure cases (finding 4) |

C is plausible and nearly complete. A and B are plausible sketches, enough to choose by.

## The eight questions

| | A | B | C |
|---|---|---|---|
| 1 Contract | Answered | Answered; versioning is its admitted weakness | Answered; decoding failure is not (11) |
| 2 Data needs | Answered | Thin: SSR and navigation for `follow` are one clause (725) | Answered, except the shell (13) and hydration (2) |
| 3 Freshness | Answered with costs | Answered with costs | Answered; the limits in 1, 5, 7 and 8 are missing |
| 4 UI | "As C" | "As C" | Partly: 4, 19 |
| 5 Logic | Answered, not enforced (18) | Same | Same |
| 6 Server | Shared text; authorisation gap (3) | Shared text | Shared text; 3, 5, 12 |
| 7 Sharing | Answered; check is partial (22) | Same | Same |
| 8 Persistence | Answered | Signature only | Answered; 14 |

## Principles and "Not wanted"

- **Nothing hidden.** C is best of the three on updates. Its real debt is 10 and 12.
- **Simplicity.** One mechanism for loading, refreshing and live updates is a true saving. Eight packages for two contexts is much ceremony, but the compiler enforces the boundary in return and the document admits the cost. Accepted.
- **Functional core.** C returns the new state where the mission offers events or "something as plain". Allowed, and the loss of history is admitted.
- **Boundaries.** Good in A and C. B's weakness is stated fairly.
- **Not wanted.** A's cache and B's log are client stores, as admitted. C holds the current answers in one signal, which is not. No design copies the Next.js model, and none changes the core, subject to finding 6.

## Claims about Xote checked in source

| Claim | Result |
|---|---|
| `Resource` and `Async` start no fetch in a server render (33) | True |
| `tracked` replaces its subtree (34) | True, `docs/agents/reactivity.md`, note 18 |
| `Router` state is one global signal (36) | True; the conclusion is incomplete (6) |
| `SSRState` registry is global, `Codec` is pure (37) | True |
| `escapeForScript` handles lower-case `</script>` only (38) | True, `src/SSRState.res:184-188` |
| `Router.link` and `Router.Link` take over modified clicks (796) | True: both call `preventDefault` unconditionally, while `Router.resi:198` says otherwise. Agents open tickets in new tabs, so a small link in the kit is better than "accepted" |
| `Computed ~equals` does not keep a block still (35, 794) | Not judged; needs running. The scheduler does have a cutoff for `~equals`, so record the exact failing shape |
| Package visibility, workspace `jsx` setting, `node:sqlite` (31, 32, 40, 41) | Not checked; for the prototype review |

No change to Xote is approved by this review. If finding 6 needs one, propose it separately.
