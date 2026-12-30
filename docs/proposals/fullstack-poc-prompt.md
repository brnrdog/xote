# Prompt: proof of concept for fullstack Xote

## Mission

Design and build a proof of concept of fullstack support for Xote: a backend server, one opinionated way to define UI, declare the data it needs, query it, shape application logic, and share code between server and client. It should feel like a new, coherent answer to "how do I build a web app", not a copy of an existing meta-framework.

The result is judged on the clarity of the model more than on the number of features.

## Start here

Read `AGENTS.md`, then the pages under `docs/agents/` it points to for SSR, hydration, routing and reactivity. Then read the `.resi` files of `SSR`, `Hydration`, `SSRState`, `Router`, `Resource` and `Async`, and `examples/ssr/`.

Build on what exists. Some facts that shape the design:

- A component body runs once. Only the reads in JSX update.
- A server render is synchronous, and `Async` starts no fetch during it. Loading data for SSR is an open problem you have to solve.
- `SSRState` and `Router` hold global state. A server handles concurrent requests, so prove that nothing leaks between them.
- `Async` is experimental; `Resource` is the stable choice today.

## Principles

In priority order. When two conflict, the earlier one wins, and you write down what you gave up.

1. **Nothing hidden.** Every behaviour can be found by following ordinary references from `main`. No file-system routing, no `"use server"`-style directives, no conventions that change meaning by file name or location, no reflection, no global registry filled by import side effects. Wiring is explicit code in one place per process. If something must be generated, it is committed, readable and small.
2. **Simplicity.** Few concepts, each with one job and one way to do it. A new concept has to replace at least as much complexity as it adds. Prefer a function and a record to a framework.
3. **Functional core, effects at the edges.** Domain logic is pure functions over immutable data. State changes are explicit: `(state, command) => result<events, error>` or something as plain. Expected failures are variants in the type, not exceptions. Dependencies are passed in as records of functions.
4. **Domain-driven boundaries.** Code is organised by bounded context, not by technical layer. A context owns its types, rules, commands, queries and UI, and exposes a narrow interface. Contexts do not reach into each other's internals or storage. Show how the compiler or a check enforces this. Note that `.resi` files hide a module's internals but do not stop any module in a package from referencing any other.
5. **Legible to engineers and agents.** Names are searchable, types state the contract, errors say what to do, and a feature's code lives together.

## Not wanted

- The Next.js model or close relatives: file-based routing, server components, server actions, per-route caching layers, build-time magic that decides where code runs.
- An ORM, a dependency injection container, or decorators.
- A second reactivity system, or a client-side store beside signals.
- Changes that make the Xote core heavier for people who only want the UI library.

## Questions the design must answer

1. **Contract.** How is a query or command declared once and used by both sides, with types, encoding and decoding, and errors? What happens when client and server versions differ?
2. **Data needs.** How does a screen say what data it needs, as a plain value that can be read, tested and composed? How is the same declaration satisfied during SSR, after hydration and on client navigation, without request waterfalls?
3. **Freshness.** After a command, how does the client know which data is stale? Consider explicit invalidation by domain events, and whether the server can push updates. State the cost of each.
4. **UI.** What is the one way to define a screen, its loading, empty and error states, and its forms, including validation shared with the server?
5. **Logic.** Where do business rules live, what may they import, and how are they tested without a server, a DOM or a database?
6. **Server.** What is the smallest server shape? Prefer web-standard `Request => promise<Response>` with a thin Node adapter. Cover routing, sessions, authorisation, logging and failures.
7. **Sharing.** How do you guarantee that server-only code and secrets never reach the client bundle? Check the built output.
8. **Persistence.** What is the boundary between a context and its storage? Provide an in-memory adapter and one real one.

## Test application

A small support desk with at least two bounded contexts: **Ticketing** (open, assign, reply, close, with rules such as "a closed ticket cannot be assigned") and **Accounts** (sign in, agent and customer roles). It must include a list with filters, a detail screen, a form with shared validation, an optimistic update that can fail, an authorisation rule, and an update one user sees after another user's action.

## How to work

**Phase 1: design, no implementation.** Write `docs/proposals/fullstack.md` with two or three genuinely different designs. For each, show the code for one full feature ("assign a ticket"), from domain rule to button, the list of concepts a newcomer must learn, and what it does badly. Recommend one. **Stop and wait for my review.**

**Phase 2: one vertical slice.** Implement "assign a ticket" end to end, including SSR, hydration, errors and tests. Report what the design got wrong and fix the design before going on.

**Phase 3: complete the app** and extract the reusable parts into a package.

Constraints throughout:

- ReScript 12 and `@xote.component`. Keep runtime dependencies to a minimum and justify each one.
- Keep the PoC outside `src/`, in its own directory. If Xote itself needs a change, describe the problem and the smallest change in the design document and ask before making it.
- Verify behaviour in a real browser, not only with unit tests.
- Say plainly what is unfinished, faked or not verified.

## Done means

- One command installs, one runs, one tests.
- A request can be traced from click to storage and back using only go-to-definition and search. Include that trace in the README.
- Domain tests run with no server, DOM or database.
- The client bundle contains no server code. An automated check proves it.
- Concurrent SSR requests do not share state. A test proves it.
- The README explains the whole model in under 10 minutes of reading, and the app has its own short `AGENTS.md`.
- **Newcomer test:** a fresh agent given only the repository adds "ticket priority" across domain, storage, query and UI. Report which files it read and changed, where it went wrong, and what you changed in the design because of it.
- An honest comparison: what this does better and worse than the usual approaches, and what would be needed before anyone used it in production.
