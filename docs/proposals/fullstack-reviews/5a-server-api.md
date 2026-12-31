# Review 5a: the simpler server API

**Verdict: good, with two blocking findings, both small to fix.** The security defaults hold against every attack tried. `Server.start` with an app, assets, a session and contexts is clear, and most mistakes are found by the compiler or at the start. But a command can report "done" for something that was refused or never stored, and the README says something untrue about who can call a form's function.

Reviewed: commits 6647620 and 82d0fc8, in a clone, on Node 22.24 and in Chromium. Misuse was tried with a second server beside `examples/minimal`, and 31 defaults were mutated in a copy.

## Blocking

**1. A command that was refused, or not yet stored, is reported as done.** `Server.commands` takes `promise<result<'stored, 'error>>` and throws `'stored` away. So any type fits, and these two compile without a warning:

```rescript
Server.commands(Api.commands, async (_, entry) => Ok(await refusing(entry))) /* a result inside Ok */
Server.commands(Api.commands, async (_, entry) => Ok(store(entry)))          /* a missing await */
```

- The first, with `refusing` giving `Error(TextMissing)`: 200 and `"result":"done"`. The person is told it worked, and nothing is logged.
- The second, with `store` rejecting after 300 ms: 200 and `"done"`, then **the whole server exits** with code 1, on the unhandled rejection. Every open screen loses its server.

Fix: ask for `result<unit, 'error>`. The compiler then refuses both. The price is a `->Result.map(_ => ())` in a context whose store returns the value.

**2. A `Server.post` runs for visitors, and the documents say otherwise.** The README's table of concepts says of a context: "Each function gets the actor, who is signed in". A route's function gets the request and the fields, no actor, and nobody has checked anything. Reproduced: a visitor's `POST /wipe` with a same-site `Origin` ran and gave 200. `Server.resi` on `post` is silent about it, and rule 10 of `AGENTS.md` names only answers and commands. This is the one place where "signed in by default" does not hold, and `actingAs` does not reach it either.

Fix, at least: say so in all three places. Better: `Server.post` gets the actor as the other two do, and `Server.publicPost` is the one for signing in.

## Minor: security

**3. Forgetting the identity in `~key` mixes two people, silently.** With `~key=user => user.role`, Ada's old tab, after Eve signed in on the same browser, sent a command that ran as Eve (200), and its stream carried Eve's data. With the id in the key: 409 and `stale`. The comment asks for "identity and rights", but `Session.make` already knows the `userId`: it could add it, and leave only the rights to the app.

**4. `HOST=""` listens on every interface.** It is common in a compose file or `.env`. The guestbook then answered on the machine's outside address, and printed the unusable `http://:4573`. Treat empty as not set. In the same line, `PORT=abc` silently becomes 3000.

**5. No list of allowed hosts.** A command with `Host: attacker.example` and `Origin: http://attacker.example` is carried out. For a signed-in app this is harmless, since the cookie does not follow. With `Session.none` on a developer's or an internal machine, a site can use DNS rebinding to read and write. Name it under Limits, or add an optional `origin` to the config, which would also settle 8.

**6. `Error(Failed("…"))` from an answer goes to the browser as the "reference"** and is not logged. An app that puts a database error in it shows that to visitors. The `.resi` says "Throw for a fault", but the constructor is there to be used. The server could log such a text and send a reference of its own.

**7. Many defaults can be lost without a failing test.** 15 of the 31 mutations were caught by the tests of the kit, the server and the example. (The browser and boundary tests were not run against them. A search finds none of these headers or limits in those files.)

| Caught | Survived |
| --- | --- |
| Visitors denied for answers and for commands; origin check on routes, on commands, and with no `Origin`; `HttpOnly`; `SameSite`; the session's length in the cookie; old session ended on sign-in and sign-out; token hashed; `next` checked on sign-out; `//` in a path; title escaped; streams end for another person | Content security policy, removed or with `'unsafe-inline'`; `frame-ancestors`; `no-store`; `nosniff` on pages and on assets; `next` checked **on sign-in**; a guessable token (the time); stored expiry ten times as long; sign-out leaving the cookie; origin compared without the port; `lang` escaped; body limit; default log; default host; files of unknown types served |

The last is a test that cannot fail: `Server_test` writes `modules.json` after the server under test has read its directory, so its 404 proves nothing. The behaviour itself is right.

**Tried, and held.** Fixation: sign-in makes a new token (two random UUIDs, stored hashed) and ends the old session. `Secure` is left out only for `localhost`, `127.0.0.1` and `[::1]`; a proxy that hides the host fails the origin check first. Expiry is checked at each request and each stream message. Traversal, encoded traversal, `modules.json` and `__proto__` under `/assets/` give 404; only top-level names read at the start are served, so a symlink matters only if the build made it. `next=/\evil.test` and the other forms lead to `/`. A 3 MB body gives 413. The 500 renders at once, 400 page loads and mixed streams all passed again.

## Minor: clarity

**8. Behind a proxy that does not pass `Host`, nothing can be sent, and the message misleads.** Forwarding with nginx's defaults does that. Reproduced with `Host: localhost`, `Origin: https://desk.example`: signing in gives 403 "This form was not sent from a page of this site", with **nothing in the log**. A command gives 400, logged as "came from another site's page". Log both, with the two hosts, and put "the proxy must pass `Host`" in the README.

**9. An image that Vite handles does not work.** `import big from "./big.png"` builds to `dist/assets/big-….png` with the address `/assets/big-….png`: 404, since only the top level of `dist` is read. Under 4 KB Vite makes a `data:` address, which the policy's `img-src 'self'` forbids. A file in `public/` does work. `Server.config` promises "scripts, styles, images and fonts". Set `assetsDir: ""` and `assetsInlineLimit: 0` in `vite.mjs`, or say that images go in `public/`.

**10. Mistakes with a route are silent.** `Server.post("sign-in", …)`, without the slash, is accepted and answers 405. `Server.post("/_command", …)` is accepted and takes over every command of the app. A form with `enctype="multipart/form-data"` reads every field as `""`. The first two can be refused at the start, as two answers for one query are; the third can throw.

**11. A sign-in screen that needs somebody signed in redirects to itself for ever**, with nothing in the log. It takes only `Shell.frame` around it. `showPage` knows that it is already at the address of `signIn`.

**12. A forgotten context is noticed late, and the advice is half right.** The screen gives a 500, and the log says to add a `Server.answer` to its `Server.context`. If the context has one and is missing from `contexts`, that sends the reader to the wrong file. Add "and that context to the `contexts` of the server".

**13. The README's table says `head` and `lang` change the security headers.** They do not, and nothing does, short of wrapping `Server.make`. So a picture from a CDN is impossible, and that is not stated.

**14. Not stated, and an app soon meets it:**
- There is no command for visitors: a public contact form has to be a `post`.
- The origin check cannot be turned off, so a webhook cannot be a `post`; and there is no `GET` that is not a page, such as a download or a health check. The way out is to wrap `Server.make` and use `NodeHttp.serve`. Such code cannot wake the open screens. One example would do.
- An unhandled rejection anywhere ends the process.
- Only some file types are served, and only from the top of `assets`.
- `actingAs` needs an actor for every user. One who has no part in that context can only be handled by throwing, which is a 500.

**15.** A malformed `Host` or a `TRACE` request writes a stack trace to stderr past `log`, so anybody can fill it. The guestbook prints Node's SQLite warning, though it has no database, because `Session` loads `Sqlite`.

## How the messages did

| Mistake | Result |
| --- | --- |
| Wrong `assets`, or started in another directory | Stops at the start; names the full path and the reason. Very good |
| Same query in two contexts | Stops at the start: "Two answers for …". Good; it does not say which contexts |
| `Session.none` with a context that needs an actor | Compiler: "actor vs unit". Clear, though nothing mentions `actingAs` |
| `contexts: [guestbook]` without `()` | Compiler, clear |
| A command that returns `()` | Compiler, clear |
| An answer that throws | 500 with a reference; the log has the stack, the page does not |
| `Ok` and `Error` swapped in a `post` | Silent by nature. `Error` for "nothing changed" is stated in the `.resi` |

## Still boilerplate

The server of the guestbook is 22 lines, and all of them are about the guestbook. What is left is around it: two `rescript.json` of 27 and 36 lines, two `package.json`, a Vite file, and codecs written by hand. That is outside the server API.

## The boundary, and whether the README is true

- Shared code of the example that names `KitServer` or `GuestbookServer` does not compile. Adding the server package to its dependencies, or binding `node:fs`, is refused by the check script. Neither bundle has a server module. `KitServer.Live` compiles from an app, and the check script refuses it.
- The trace was followed step by step, by definition and by search: right throughout, including the new step 4 to 5 and `Live.raise`. Searching `"ticketing"` also finds `Sqlite.migrate(~context=…)`, which is harmless.
- Untrue: findings 2 and 13. The rest that was checked is true.

## Install, test, start, example

All four work from the clone. `npm install` took 2 s, and `npm test` 39 s, with everything passed, browser tests included. `npm start` and `npm run example` served on the `PORT` given. In Chromium, an entry signed in one window of the guestbook appeared in the other, `<b>` was shown as text, and an empty entry gave "Write something."

## Not verified

A real proxy with TLS, DNS rebinding in a real browser (only the request it would send), and any runtime but Node.

One slip by the reviewer: a `rescript` build ran once in `/home/user/xote` instead of the clone. It rewrote ignored compiler output only; no tracked file changed.
