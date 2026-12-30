# Review 3a: correctness of the complete app

Reviewed: commit `a0adbdd`, from a fresh clone, on Linux with Node 22.24 and Chromium from Playwright. I read the mission, `fullstack/README.md`, `fullstack/AGENTS.md` and the source of `fullstack/`, and opened reviews 2a and 2b only after testing. Security and simplicity have their own reviews.

**Verdict: nearly.** Every required feature works, and no stored data was lost in ordinary use. Two findings are blocking. Both lose what a person typed or did, and both have small fixes.

`npm install`, `npm test` and `npm start` work as the README says. `npm test` passes everything, browser tests included. "Browser" below means my own scripts, with their own servers and databases.

## Blocking

### 1. A finished command pulls the person away from the screen they went to

- **Reproduction (browser).** As Carl, fill in "New ticket" with `/_command` delayed by 3 s. Press "Open ticket", then "Support desk", then "Password reset mail is late", and type a reply.
- **Result.** When the command finishes, the page jumps to the new ticket. Pressing Back shows the reply field empty: the text is gone. With only the list opened in between, the page jumps too.
- **Cause.** `Page.action` calls `onDone` whether or not its screen is still shown, and `NewTicket.Form` calls `Router.push` in it. The new screen then replaces the one being used. `Action.res` says that `onDone` runs when "the new answers are shown", which is not so here: the screen has been left and nothing is shown.
- **Fix.** Do not call `onDone` for a screen that is over. Every form that navigates when done will copy this one.

### 2. "The other forms are disabled until then" is false for the assign form

- **README, Limits:** "Before the script runs, only links, signing in and searching work. The other forms are disabled until then."
- **Reproduction (browser).** As Ada on `/tickets/t1`, with `client.js` delayed by 1 s, type "draft" in the reply field and press "Assign".
- **Result.** The browser submits the form itself and loads `/tickets/t1?`. The ticket is still assigned to "Nobody", there is no message, and the typed reply is gone. `NewTicket` is guarded against exactly this, and so is the reply form.
- **Cause.** `TicketDetail.Assign` has a plain `<button type_="submit">` where the other forms use `TicketForm.Send`. "Assign to me" and "Close ticket" are enabled before hydration too. They do nothing when pressed, silently.
- **Fix.** Disable all three until the page is live, and test the assign form as the new-ticket form is tested.

## Minor

**3. Keyboard focus is lost on two main paths, although a test says it never is.**

- Ada tabs to "Assign" and presses Enter, giving the ticket to Grace. The focus goes to `body`, not to the heading. No other agent is left to choose, so the form is hidden. `keepFocus` seems to run too early: Chromium moves the focus off a hidden element only later, so the button still counts as focused at that moment. Focus goes the same way when that assignment is refused.
- "Send reply" with the keyboard: the button is disabled while sending, and the focus goes to `body`.
- In both cases the next Tab or Shift+Tab continues nearby, so this mostly hurts screen readers.
- The test "an agent gives a ticket to another one, and focus is never lost" uses this form with a mouse click and checks the focus only for the other two buttons. The README's limit mentions only a button removed by "somebody else's change".

**4. Going back before the next screen has arrived deletes a draft that is on show.** Type a reply, click "Support desk" with `/_live` slow or the server down, then press Back. The ticket and the draft are still there, since that screen never left. When the answers come, it is made anew and the draft vanishes. `openLocation` could keep `showing` when the location is its own again.

**5. A second assignment during the first is dropped without a word.** With commands delayed by 1.5 s: "Assign to me", then "Assign" to Grace. The second button is enabled and does nothing, now or later. "Close ticket" and the reply form are disabled while sending; this one is not. The README does say that `run` does nothing then, but the person is not told.

**6. SQLite cuts a text at a NUL character.** A new ticket with the text `…𝒳\u0000 end\n\nlast` was accepted, and shown and reloaded as `…𝒳`. The rest is lost silently. The in-memory store keeps it, so the two adapters differ, and sending the same `OpenNew` again should then be refused as `AlreadyExists` (by reading). Hard to type, easy to send. Refuse or strip it in `textProblems`.

**7. Two messages by one person in the same millisecond show as the first one twice.** `TicketDetail` keys messages by author and time. I put such a second message, "twin", in the database: the page shows "The print button does nothing." twice and "twin" never. 120 replies sent at once over HTTP did not collide, so this is unlikely today. The position in the list is a safe key, since messages are only added.

**8. At 320 px every signed-in page scrolls sideways by 7 px,** because the "Sign out" button does not fit. From 340 px on nothing overflows.

**9. Small untruths in the README.**

- After a deploy "nothing is sent": the command is sent. The server answers 409, and nothing is carried out.
- "A stream that breaks is opened again after two seconds": only when the browser has given up. Otherwise `Client.listen` leaves it to the browser and its own delay.
- "Only links, signing in and searching work" without the script: signing out is a plain form as well.

**10. No test covers `BEGIN IMMEDIATE`.** With a plain `BEGIN`, the store and SQLite tests pass. It matters only when a second process writes to the file.

**11. After a failed sign-in the email has to be typed again.**

Known and accepted in the design, seen again: Ctrl-click on a link opens no new tab, and a list row that changed is rebuilt, so a focused link in it loses the focus. The README's limits mention neither.

## What held

| Area | What I did and saw |
| --- | --- |
| Commands by role and state | Read `decide` against its table test: every command, by agent, owner and stranger, with no ticket and an open, assigned and closed one. In the browser, the buttons agree for Ada, Carl and Dora on open and closed tickets, and another customer's ticket is "Not found" |
| Forms | 121 and 5,001 characters are refused before sending. Two submits in one tick send one command and store one reply. Text with markup, `</script>`, a comment, emoji, Hebrew and line breaks comes back exactly, also after a reload and in the title |
| Lost reply | The server did the work but the response was cut off. The message is right, sending again opens no second ticket, and sending an edited text is explained |
| Refused optimistic update | Assigned to Grace at once. Dora closes the ticket meanwhile. Back to "Nobody", with the reason |
| Locked database | Shown at once, taken back after 2 s with a reference, and works again after |
| Filters and search | Status, assignee and text combine. Eight steps, back, forward and quick mixes of both end on the right address, rows, field and marked filter. Unknown values are ignored |
| Live updates | A customer's change reaches an agent's ticket, and a filtered list drops the row. A second tab follows, and reloads when somebody else signs in |
| Server down, restart | Status shown, draft kept, stream resumed. The page is identical after a restart and the session still works |
| Deploy while open | Two people are told, a command is not carried out, and the next navigation loads the new bundle |
| Concurrent writes | 120 replies by two people at once: 120 stored, 120 shown, live and after a reload. Two agents assigning at once end with one assignee on both screens |
| Signing out | Back shows the sign-in page. A sign-out that takes 1.5 s still ends on `/sign-in` |

**The trace** is correct at each of its eleven steps, and so are the two short ones below it. The search for `"ticketing"` in step 4 also finds package files, the migration's name and tests, but only one `context:` among the sources. Adding a command case makes the compiler point at `decide` and at `encode`, and not at `decode`, as the README says.

**The tests test something.** I made 14 mutations of the compiled code. Seven of the eight on the server were caught; the eighth is finding 10. The server mutations were: list order, message order, two `DO UPDATE` columns, visibility, `Live.raise`, rollback and `BEGIN IMMEDIATE`. All six on the client were caught: revision order, dropping the assumption, the guard against sending twice, `keepFocus`, visibility and the focus of a new screen.

## Not checked

Other browsers, screen readers, a real phone, a proxy or HTTP/2, load, two server processes on one database, expiry of a session, and Xote's own test suite.
