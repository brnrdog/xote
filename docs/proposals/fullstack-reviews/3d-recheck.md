# Review 3d: recheck after the fixes

Reviewed: commit `3dba9c0` (fixes in `78be2ce`), from a fresh clone, on Linux with Node 22.24 and Playwright's Chromium. The browser results come from my own scripts, with their own servers and databases, not from the repository's tests.

**Verdict: pass. Nothing is blocking.** Both blocking findings of 3a are fixed, the planted stream mix-up of 3b is caught, and I found no new blocking problem. The README's instructions led to a working field and a working query. What remains is mostly in how the README describes adding things.

`npm install` and `npm test` pass on the clean clone (30 s, browser tests included).

## Blocking

None.

## The earlier findings

| Finding | What I did | Result |
| --- | --- | --- |
| 3a-1, `onDone` pulls the person back | "Open ticket" with `/_command` delayed by 2 s, then left for the list, for another ticket with a reply half typed, and for a second "New ticket" with a draft | **Fixed.** Address and text stay in all three. Without leaving, the form still leads to the new ticket |
| 3a-2, buttons on before the script runs | As Ada, `client.js` delayed by 1.5 s, "draft" typed, "Assign" clicked | **Fixed.** All four buttons are disabled, there is no page load, and the draft survives hydration |
| 3b-1, streams that share answers | Planted a map of answers by revision and questions, without the viewer, in `streamAnswers`. Ran `server_test.mjs` 3 times | **Caught**, 3 of 3, by "streams and replies … never mix". Unplanted: 3 of 3 pass |
| 3b-1, second plant | A module-level record from which a reply takes the latest viewer | **Caught**, 3 of 3, by the same test. The boundary check sees neither plant |
| 3a-3, focus | "Assign" and "Send reply" with Enter | Fixed: the heading, and the button itself |
| 3a-4, going back early | Draft, link with `/_live` held, Back, then a change by Ada | Fixed: the draft stays, and the page still gets live updates |
| 3a-5, second assignment | During the first | Fixed: "Assign to me" is `aria-disabled` |
| 3a-6, NUL | In the browser | Fixed: refused, with a message |
| 3a-8, 320 px | A ticket as an agent | Fixed: 320 px wide |
| 3b-2, module state | Seven spellings planted | Five are caught that were missed or doubtful before, and so is `lazy`. `[0]` is still missed. `AGENTS.md` now claims only "the common forms" |
| 3b-4, token hash | Read the database | Fixed: 64 digits |

## The instructions, followed literally

**A field: `origin`, a text on `summary`, stored and shown.** It works, also on a database made by the version before: the migration ran and old tickets show the default. The compiler stopped, in turn, at `openNew`, `Ticket.summary`, both halves of both codecs, `summaryOfRow`, the store's `read`, the seed and the tests. A field missing from `encode` is an error, as claimed. The forgotten `INSERT` was found by the SQLite contract test, as claimed.

**A query: `ticketing.count`, with a screen `/stats`.** It works, and follows another person's change live. With the answer forgotten, everything compiles, and `server_test.mjs` fails with `/stats: No answer for the query "ticketing.count"`, and names `Service.res` as the place to add it. With the screen not `public`, the compiler is silent and `npm run check` names it, as documented. The whole suite passes with both additions.

## Minor

**1. "Write `field: _` if not" does not work as the README describes it.** The field is then missing in `decode`, which has to build the same record. The compiler stops there ("Some required record fields are missing: origin"), and nothing says what to write.

- With an invented value such as `""` it compiles, and the browser holds a false value of the domain type. `~assume` and `decide` run on that.
- The round-trip tests of `ticket` and `summary` then fail, unless the test value equals the invented one.
- No field in the app is private in this way. The one real private value, the password hash, uses a separate type: `account` holds a `user`.
- *Fix:* recommend that pattern for private fields.

**2. "A variant without contents needs neither: add it to the list given to `Codec.named`" misleads twice.** It stands under "A command".

- A command without contents, such as `Close`, *is* in a hand-written codec and does need a `decode` case. No such list exists for `action` or `error`.
- Where there is a list, forgetting it goes unseen. I added a status `Waiting` to the type and to the names, and not to the list: it compiles, and all 41 domain, codec and store tests pass. In the database such a ticket would fail to load.
- *Fix:* say that a variant *all of whose cases* are without contents is one line in the list, and still needs its value in the test.

**3. A forgotten case is only a warning.** After adding `Reopen` to `action`, `rescript` names `decide` and `encode` as the README says, but exits with 0, and only while those files are compiled again. A forgotten field is an error. *Fix:* `"error": "+8+9"` in the `rescript.json` files.

**4. The contract test finds a missing column only for the right value.**

- With the migration's default as the test value, a forgotten `INSERT` column passes.
- A forgotten `DO UPDATE SET` is seen only if the test's `changed` ticket changes the field.
- *Fix:* the README says "give it a value there". Add "other than the default, and change it in `changed`".

**5. A reply can be sent twice without a word.** Send a reply with a slow command, click a link whose screen is slow too, and press Back after the reply is done. The text is still in the field, there is no message, and "Send reply" stores it a second time (3 messages, then 4). The decision log, entry 40, accepts the first half ("finds the reply sent and its text still in the field"). The README's "Nothing is sent twice" is about the kit and gives no hint of it. This is narrow, and the reply is visible above the field. Clearing the field does not take anybody anywhere, so it need not depend on `isLeft` when the screen is still the one on show.

**6. The check for conditions on `page.data` sees one spelling.** `if Signal.get(page.data)…` is caught. `switch page.data->Signal.get {…}` and `Signal.get(page.data) … ? … : …` are not. `AGENTS.md` admits to "common forms" for this rule, but the arrow is the usual ReScript spelling, and the ternary is used in this app.

**7. A trap for newcomers that no document here names.** In JSX, `<p> {let (a, _) = Signal.get(page.data); Int.toString(a)} </p>` compiles and never updates: the `let` is evaluated once, outside the tracked part. I fell into it, and my screen was silently frozen. `AGENTS.md` rule 5, "Text and attributes read `page.data`", reads as if this were fine. One line under "Pitfalls" would do.

**8. "This is all of the client's and the contract's side"** is said of the README's sample. The sample is trimmed, and the codecs it names, which are the longest part of a feature, are not in it. "Without the codecs" would be true.

## Not checked

Findings 3a-7 and 3a-10, and 3b-3 and 3b-5 to 3b-9, beyond reading the fix or its test. Also other browsers, screen readers, load, and Xote's own test suite.
