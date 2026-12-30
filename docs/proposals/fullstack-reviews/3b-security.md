# Review 3b: security

An independent review of commit `a0adbdd`, in a fresh clone. I built it, ran `npm test` (all passed, 24 seconds), read the bundle, attacked a running server with `fetch`, raw sockets and Chromium, and planted mistakes in a copy to see which the checks catch.

**Verdict: no blocking finding.** I found no way to read or change another person's data, to act without the right role, or to get server code into the bundle unnoticed. The minor findings are mostly about checks that prove less than the documents say.

## Blocking

None.

## Minor

### 1. No test notices when live streams share answers between people

The concurrency tests cover page loads only. A likely optimisation breaks the streams unseen: "streams with the same questions share one round of answers per revision".

In `streamAnswers` (`kit/server/src/Server.res`), I kept `answerAll(viewer, questions)` in a map under revision and questions, without the viewer. Four people then held 24 streams and sent 300 commands at once, asking `accounts.me` and `ticketing.tickets`:

| Build | Sets of answers received | Of another person |
| --- | --- | --- |
| As committed | 7,524 | **0** |
| With the planted map | 7,524 | **5,418** |

With the plant, `check-boundaries.mjs`, all 20 server tests and all 18 browser tests passed. A second plant passed the check and the 20 server tests too: a module-level record from which the reply to a command takes the latest viewer.

The code is right today, and "concurrent SSR requests do not share state" is proven (see below). But the stream is where this design is most tempting to optimise. Smallest fix: one test in which an agent and two customers hold streams with the same questions while commands arrive, and each may receive only their own data.

### 2. The module-level state check misses ordinary spellings, and `AGENTS.md` says it is checked

`AGENTS.md` lists "Nothing mutable at module level" among the four rules "checked by `npm run check`". Appended to `contexts/ticketing/server/src/Service.res`, `ref(None)` and `lazy (Map.make())` are caught. These are not:

- `Map.fromArray([])` and `Dict.fromArray([])`
- a record with a `mutable` field, and `{contents: None}`
- `[0]`, a filled array that can still be changed
- `Belt.MutableMap.String.make()`, `MaybeSignal.make(0)` and `` %raw(`new Map()`) ``
- `makeCache()`, or anything else a function returns, such as `TicketStore.memory()`

Only the comment in the script admits to a gap, and only to the `mutable` record. Add `fromArray` and the like, and say "catches the common forms" in `AGENTS.md`.

### 3. The bundle check proves "no server module", not "no secret"

The list of modules is a sound check, and caught every import of server code I tried. Text that ends up inside an allowed module is not seen. Each of these was in `client.js` while the check printed "no server code":

- `"SELECT * FROM accounts WHERE email = ?"` in shared code. Only `CREATE TABLE` is looked for
- `("ada@desk.test", "demo")`, the seeded sign-in, copied into `App.res`
- `"sk_live_51SECRET"`, a literal key
- `import.meta.env.VITE_MAIL_KEY`, filled in by Vite from `app/ui/.env`. The source check looks for `process.env` only
- `@inline let smtpPassword = "…"` in a new package outside `kit`, `app` and `contexts`. The script does not know such a package, so it does not object to the dependency, and the compiler leaves no import behind. Without `@inline` it is caught

No check finds every secret. Cheap improvements: refuse a local package the script does not know, add `SELECT … FROM`, `INSERT INTO` and the seeded addresses to `serverOnlyText`, and refuse `import.meta.env`. State the remaining limit in the README.

### 4. The stored hash of a session token is cut to 64 bits

`Service.tokenHash` is `Server.hash`, which keeps 16 of the 64 hex digits of SHA-256. The database confirms it: `length(token_hash)` is 16. The comment says "a stolen database signs nobody in". But any string with the same first 64 bits is accepted as the cookie, so an attacker with the database needs about 2^64 guesses offline, divided by the number of live sessions, not 2^244. That is expensive but not out of reach. It cannot be done against the server. `Server.hash` is meant for stamps: use the whole digest for tokens.

### 5. A customer can tell whether a ticket id exists

`decide` answers `NoSuchTicket` for somebody else's ticket "so that nobody can find out ids". `OpenNew` gives it away. As Carl, with `{"type":"openNew","subject":"a","text":"b"}`:

- `t2`, which is Dora's: `{"refused":"noSuchTicket"}`
- `t9`, which does not exist: `{"refused":"badId"}`

A well-formed id that is free opens a ticket instead. Real ids are 128 random bits, so this matters for the seeded ones only. Nothing of the ticket is shown. Check the form of the id first, or correct the comment.

### 6. A visitor can write lines of their own into the log

Names from the request are logged as they came. A stream, without signing in, that asks for the query `"x\n[deadbeef] FORGED log line"` logs:

```
[c67e0df0] There is no query "x
[deadbeef] FORGED log line".
```

The same goes for the `context` of a command. The reference is what ties a message to a log line, so it should not be possible to forge one. Use `JSON.stringify` on the name, as is done for inputs, and cut long ones: a command's body may be 1 MB and is logged whole when it does not decode.

### 7. `constructor` and `__proto__` are found as handlers

`Dict.get` also finds what a plain object inherits. A command with the context `constructor` gives a 500 and `TypeError: match$2.handle is not a function`, instead of the 400 that names the known contexts. Queries behave alike. Nothing leaks and nothing runs. Use a `Map`, or `Dict.has` first.

### 8. A rule that keeps data from customers has no test

`Ticketing.Api` says that a customer is told of no agents. After changing `agents: []` to `agents: await agents()` in `Service.res`, `npm test` passes completely. The behaviour is right today. (Dropping `canSee` from the `ticket` answer is caught.)

### 9. Limits that the README does not state

It does state unlimited streams and password guesses, blocking password hashing, the single process, and late notice of an expired session. It does not state these:

- The cookie is not `Secure` unless `SECURE_COOKIES=1`. The README calls that an "obvious thing", without saying it is needed as soon as there is TLS
- An empty database always gets four accounts with the password `demo`, two of them agents, also with `HOST=0.0.0.0`
- The origin check compares the host and not the scheme, so a page on `http://` can post to `https://` on the same host. Only a comment in `Web.res` says so. I confirmed that `Origin: https://127.0.0.1:4873` is accepted on the `http` server

## What I checked and found right

**Bundle.** `client.js` holds 73 modules, all from shared packages, Xote, signals or the ReScript runtime. It has no SQL, `scrypt`, seed data or `node:` import: one match for `node:` is an object key. There is no source map, and `modules.json` is not served. Planted and caught: `@module` bindings to `Seed`, `TicketStore`, and a server module with only a constant, a bare `crypto` import, and `process.env`. Naming a server package without depending on it does not compile.

**Authorisation.** I sent all four queries, over the stream, as a visitor, as the wrong customer and as an agent. I sent all four commands as a visitor and as the wrong customer.

- A visitor gets `notSignedIn` for everything, with 401 for commands
- Carl gets `notFound` for Dora's ticket, and his list holds only his own. He is refused `assign` on his own ticket (`agentsOnly`)
- Dora's ticket and one that does not exist give Carl the same 404 page, apart from the id
- A forged stamp gives `stale` and no data. The reply to a refused command holds only what its sender may see
- Faults show a reference, with details in the log only

**Shared state.** As committed, no answer went to the wrong person (table above). Leaks planted in page loads make the tests fail: answers cached by question for 1 ms (6 tests), the viewer in a module-level record (2 tests), and the router's location set before an `await` (1 test).

**Sessions, in Chromium.** Signing in as somebody else in a second tab reloads the first, which then shows nothing of the previous person. The back button after signing out leads to the sign-in page. When a session has expired, or an agent has become a customer, the next change removes the data from the open page. A cookie planted before signing in is replaced, and the old session is deleted.

**Web surface.**

| Subject | Result |
| --- | --- |
| XSS | A subject and text with `</script>`, `<SCRIPT>`, `<!--`, quotes, `<img onerror>`, `$&` and U+2028 stay text in the title, the markup, the page data, after a reload and by link. So does `?next=` |
| Open redirect | 10 forms of `next` that point elsewhere, among them `//`, `/\`, a tab, `/.//`, `/..//` and `javascript:`, all lead to `/` |
| CSRF | A missing, `null` or foreign `Origin`, and another port, are refused for commands (400) and signing out (403). The cookie is `SameSite=Lax` and `HttpOnly` |
| Header injection | CR and LF in `next` are removed or stay encoded |
| Sign-in | The same reply for an unknown address and a wrong password. Median of 40 tries: 36.3 and 35.9 ms against 35.5 and 36.2 ms. Passwords use `scrypt` with a random salt. The four seeded accounts share one hash, which only tells that they have the same password |
| SQL | Every value is a parameter. An injected `status` does not decode |
| Assets | Two fixed addresses. `..`, `%2e%2e` and `..%2f` give 404 |
| Limits | A body over 1 MB gives 413, a long URL 431, and a test shows that over 20 questions are refused |
| Headers | A strict CSP without inline scripts, `nosniff`, `no-store`, `same-origin` referrer, and no framing |

## Not checked

A server behind a real TLS proxy, long runs under load, slow clients, browsers other than Chromium, and the dependencies' own code.
