# AGENTS.md

Xote Live, a kit for fullstack apps on Xote, in `live/` (`Live` and `LiveServer` in code), and four apps on it, in `examples/`. The support desk, `examples/desk`, is the largest. Read [`README.md`](./README.md) first: it has the model, a trace from click to storage, and how to add things.

## Commands

```bash
npm install
npm test                # everything, about a minute
npm run test:domain     # rules, codecs, pages: seconds
npm run check           # boundaries and bundle, after `npm run build`
npm run example desk    # or minimal, lunch, chat
npm run new todo-list   # a new app, from the guestbook; add `lunch` for one with sign-in
npm run dev desk        # the same, and rebuilds and restarts after each change
```

Edit `.res`, never `.res.mjs`. The browser tests use the built bundle: `npm test` builds it, `node --test` does not.

## Where things live

In a small app everything is in `examples/<name>/shared` and `examples/<name>/server`, and its tests in `test.mjs`. In the desk, with paths from `examples/desk`:

- Rules of a context: `contexts/<name>/shared/src/<Thing>.res`. Data and pure functions only.
- Its contract: `Api.res` and `…Codec.res` beside it. Its words: `…Text.res`. Its addresses: `…Url.res`.
- Its screens: beside those.
- Its server side: `contexts/<name>/server/src/Service.res`, whose `make` returns a `Server.context`, and `…Store.res`.
- Which address shows which screen: `shared/src/App.res`. Which contexts the server has, and how they meet: `server/src/Wiring.res`.
- What the server does by itself: the table in the README, under "What `Server.start` does for you".
- Example data: `server/src/Seed.res`. It never replaces what is there: delete `data/` to see a change.
- Style: `shared/src/desk.css`.
- Tests: `tests/` beside each `src/`. Whole app: `server_test.mjs`, `browser_test.mjs`. What they share with other apps: `tests/harness.mjs` in the root.

## Rules

`npm run check` checks 1, 2 and 4, and catches the common forms of breaking 3 and 5. Nothing checks the others. They hold for any app on Xote Live.

1. A context does not refer to another context. What it needs from outside is an argument, passed in `Wiring.res`.
2. A domain module uses no clock, signal, binding or `Live`. They are listed under `domain` in the `package.json` of their package.
3. Nothing mutable at module level: every request would share it.
4. In a component, `Effect.run` goes inside `View.onMount`. Elsewhere it would run on the server, for ever.
5. In JSX, an `if` or `switch` reads a `page->Page.select(…)`, never `page.data`, which would wipe a half-typed form at the next change. Text and attributes read `page.data`.
6. Forms go outside conditions that can change while the page is open. To make one disappear use `hidden`, and not while it holds text or a message. A condition on who is signed in is fine, since the page reloads when that changes: `NewTicket.res` leaves the form out for agents, and so should anything one role must not see.
7. The root of a row in `View.For` is an element: `<li> <Row /> </li>`.
8. A field's `value` is not bound to a signal: that wipes what was typed before the script ran. Use `Live.Form.Field` for text and `Live.Form.Choice` for one of a few, which take a signal and do not. `Live.Form.Button` is for whatever sends a command, in a form or not.
9. Reading is `Async`, and Xote Live does it: declare needs. A command is a plain promise: use `Page.action`, with one action for commands that have to arrive in order. Do not start one from a computed or an effect: it runs again whenever something it reads changes, and would send again.
10. A function in `Server.answer` or `Server.commands` never runs for a visitor. It still has to check what this actor may see. `Server.publicAnswer` and `Server.publicPost` run for anybody: say why where you use the first.
11. The server decides. What the browser hides or assumes comes from the same `decide`.

## Pitfalls

- In JSX, `{let x = Signal.get(page.data).x; …}` is read once and never updates. Write the read where the value is shown, or use a `Computed`.
- The compiler checks that a codec has every field, and a name for every case. It does not check that every case is in the list of `Codec.variant` or `Codec.named`. The round-trip test does, if you add a value.
- In a codec, `s.field` stands for the value itself: it cannot be changed there, or put inside another record. The codec throws when the module is loaded, and names the field.
- Nor does it check SQL. The contract test in `TicketStore_test.res` runs on both stores.
- `~assume` can be applied to data that already has the change. Setting a value twice is fine, adding a message twice is not.
- A component's body runs once. `Signal.peek(page.data)` there is right only for what cannot change, such as the ticket's id or who is signed in.
- `@xote.component` and `.resi` do not go together: the PPX fails with `End_of_file`.
- A browser test fails when Xote warns of anything, such as an element that hydration did not find.
- To try something by hand with two people, `startServer` in `tests/harness.mjs` and `signIn` in `examples/desk/browser_test.mjs` do what the browser tests do.
- Each browser test has a server and data of its own. A refused command makes Chromium itself log a 422.
- When a server test gets `failed`, `why` beside it is what the server logged.
- A module that another package uses has to be under `public` in `rescript.json`.
- After changing Xote's own `src/`, run `npm install` here: it is a packed copy.
