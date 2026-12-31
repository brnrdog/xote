# Review 5d: recheck of the fixes, the queue and the lunch poll

**Verdict: pass. Nothing blocking.** Both blocking findings of 5a and the lost click of 5c are fixed. The queue in `Page.action` held against every order of clicks, refusals and pushes that was tried. What is left is small, and most of it is a sentence missing from a document.

Reviewed: commit 501b7bc, in a clone at 64e878c. `npm install` and `npm test` pass (39 s, browser tests included). The attacks below ran in Chromium against the real servers, with each command held and released by hand.

## 1. The earlier findings

| Finding | Result |
| --- | --- |
| 5a-1, a refusal inside `Ok` | Fixed. Does not compile: "This has type `result<unit, …>`, expected `unit`" |
| 5a-1, a missing `await` | Fixed. Does not compile: "This has type `promise<unit>`, expected `unit`" |
| 5a-2, a form's function runs for visitors | Fixed by name and by text. It is `publicPost`; `Server.resi`, the README's table and rule 10 of `AGENTS.md` say that anybody can send it |
| 5c, the lost click | Fixed. A, B, A within one held reply: each shows at once, all three are sent in order, and the last counts for everybody |
| 5a-4, `HOST=""` and `PORT=abc` | Fixed: the printed address is 127.0.0.1, and a clear error |

The other minor findings of 5a were not all repeated.

## 2. The queue

| Attack | Result |
| --- | --- |
| Pizza, Sushi, Pizza, Tacos by Ben, while Ada withdraws Sushi and Cleo votes for Tacos | Right after every step. Cleo's vote shows under Ben's assumption, the refused Sushi changes nothing, and the end is the same for all and after a reload. The reason for the refusal shows when the queue is empty |
| The same button three times; "Withdraw" double-clicked | One command each |
| Server stopped with two waiting | One request fails, the others are dropped, the page goes back to the server's last answer and says so. It recovers by itself |
| Server never replies | After 20 s the same, for the whole queue at once |
| New version deployed | 409, all dropped, the page says so, half-typed text stays |
| Another person signs in, in a second tab | The page reloads as the new person. Nothing that waited is sent as them |
| Another screen opened while three wait (support desk) | All three are sent, in order. Others see the last |
| Reload or sign-out while commands wait | **Lost without a word**: finding 1 |

## 3. The lunch poll with three people

Voting, moving a vote, and counts were right on all three screens. "Withdraw" shows only for the proposer and only without votes from others. Forged commands were refused: `notYours`, `hasVotes`, `placeGone`. After a restart, open pages came back without a reload, with votes and sign-ins kept. Wrong password, unknown name, HTML as a name and a password of 5000 characters all give "Name or password is wrong."; " ada " signs in. Empty, too long and duplicate places give their reasons, and HTML in a name is shown as text.

As teaching code it is good: rules in one pure module that both sides use, check and write in one transaction, no workaround left in the screen. Findings 3 to 5 are what a reader would learn wrongly.

## 4. "Start your own app", literally

It works. Every step was left out once for a copy of the guestbook, and the build or the check named each, with the file and what to write. The finished copy was found by `npm run example`, `npm run check` and `npm test`, which passed. Copying the poll works too, with finding 2.

## Blocking

None.

## Minor

**1. Votes that wait are lost when the page goes, and nothing says so.** Hold the reply to a vote for Pizza, vote for Sushi, and reload: the page had shown "Sushi, your vote", and everybody now has Pizza. Signing out does the same, and there the person never learns of it. The README says that what waits "is sent after it", with no exception. Before the queue, the second click did not pretend. Add it to "Limits", or ask before leaving (`beforeunload`) while something waits.

**2. A copy of the poll uses the poll's database.** Step 2 of "Start your own app" lists what to rename and leaves out `data/lunch.sqlite` in `Main.res`; nothing notices. Copied to `examples/dinner` and run in the same directory, it shares people, sessions and votes with the original. With one more column in its first migration, every page is a 500, since that migration has "already run". Say it in step 2, or let the check find it as it finds `examples/<other>`.

**3. The poll can refuse a click it allowed.** Vote for your own place, then withdraw it at once, with the vote 400 ms late: the place goes, and the page says "That place is not in today's poll any more." `Place` makes a second action for withdrawing, so the two can overtake each other. Rule 9 of `AGENTS.md` asks for one action when the order matters. Use one, or say in a comment why not.

**4. The guestbook deletes what was typed while sending.** Send "first", type "second, half typ" before the reply: `onDone` empties the field. The poll and the desk make their field read-only meanwhile; the example that people copy first does not.

**5. Midnight.** With the server's clock moved on a day, Ada's vote for yesterday's place is refused and her page turns to the new day. Ben's goes on showing yesterday. The README has this under "Limits", but the comment in the poll's `Main.res`, "A new poll starts at midnight", does not hint at it.

**6. A decoder or a view that throws locks its action.** If an error codec's `decode` throws, or showing the answers does, `sendFirst` rejects: `state` stays `Sending`, and later commands show their assumption and are never sent. Reproduced in a unit test with a connection by hand. It takes a bug in the app, but `assume`, which can throw as well, is guarded. Settle as `NotDone(Denied(Failed(…)))`.

**7. The README is narrower than the code about what is dropped.** "If no reply comes they are dropped": so they are after a fault (a reply with a reference) and after a deploy. The comment in `Action.res` is right.

**8. A repeated command is not always a mistake.** "The same command twice in a row is sent once" is wrong for a command that means "one more" or "toggle". `Action.res` says what happens, not the consequence. One line: name the state you want, as `Vote` does.

**9.** Every "Vote" and "Withdraw" button in the poll has the same accessible name, so a screen reader's list of buttons does not say for which place.

No other false statement was found in the README, `AGENTS.md` or the kit's README.

## Not verified

A real slow network (delays were made in the browser), Firefox and Safari, a proxy with TLS, and several tabs of one person voting at once.
