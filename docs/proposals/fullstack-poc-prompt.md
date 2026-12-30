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

The whole run is carried out by agents. No human checks anything until it is finished, so do not stop to ask. Where something is ambiguous, choose, record the choice and why in `docs/proposals/fullstack-decisions.md`, and go on.

### Roles

- **Lead** (you): plans, delegates, settles disagreements and keeps the decision log.
- **Builders**: write the design and the code.
- **Reviewers**: check it. Every check below runs in a **new agent in a new thread** that has not worked on the thing it checks.

### Rules for reviews

- Give a reviewer the repository, this prompt, the artifact and the criteria. Do not give it the builder's reasoning, summary or claims of success.
- A reviewer verifies for itself: it runs the commands, opens the app in a real browser and reads the built bundle. It reports each finding with evidence, marked *blocking* or *minor*, and does not edit what it reviews.
- A builder fixes every blocking finding or answers it with evidence. Then another new reviewer checks again.
- After three rounds on the same finding, the lead decides and logs both sides. A failing test or an unmet "Done means" item cannot be decided away: report it as unmet.
- Save each review under `docs/proposals/fullstack-reviews/`.

### Phases

Each phase starts only when the one before it has passed review.

1. **Design, no implementation.** Write `docs/proposals/fullstack.md` with two or three genuinely different designs. For each, show the code for one full feature ("assign a ticket"), from domain rule to button, the list of concepts a newcomer must learn, and what it does badly. *Review:* two reviewers, separately. One attacks the designs against the principles and the unwanted list. The other tries the riskiest claims in throwaway code. The lead then picks a design.
2. **One vertical slice.** Implement "assign a ticket" end to end, including SSR, hydration, errors and tests. Record what the design got wrong and fix the design. *Review:* code, behaviour in the browser, and whether the code still matches the design.
3. **Complete the app** and extract the reusable parts into a package. *Review:* separate reviewers for correctness, security (bundle contents, authorisation, state shared between requests) and simplicity (what can be deleted).
4. **Newcomer test**, described below. Fix what it exposes, then repeat it with another new agent and another small feature.
5. **Final audit.** A new reviewer checks every "Done means" item from a clean clone, and every statement in the report against the code.

Constraints throughout:

- ReScript 12 and `@xote.component`. Keep runtime dependencies to a minimum and justify each one.
- Keep the PoC outside `src/`, in its own directory. If Xote itself needs a change, describe the problem and the smallest change in the design document. A reviewer must agree before it is made. Keep each such change in its own commit and follow `AGENTS.md`.
- Verify behaviour in a real browser, not only with unit tests.
- Say plainly what is unfinished, faked or not verified.
- Work on a branch. Do not merge it or publish a package.

## Done means

- One command installs, one runs, one tests.
- A request can be traced from click to storage and back using only go-to-definition and search. Include that trace in the README.
- Domain tests run with no server, DOM or database.
- The client bundle contains no server code. An automated check proves it.
- Concurrent SSR requests do not share state. A test proves it.
- The README explains the whole model in under 10 minutes of reading, and the app has its own short `AGENTS.md`.
- **Newcomer test:** a fresh agent given only the repository adds "ticket priority" across domain, storage, query and UI. It runs in a new thread with no other context. Report which files it read and changed, where it went wrong, and what you changed in the design because of it.
- An honest comparison: what this does better and worse than the usual approaches, and what would be needed before anyone used it in production.

## Handover

The final review is the first time a person looks at the work. Write `docs/proposals/fullstack-report.md` so it can be read on its own:

- What was built and how to run it.
- Each "Done means" item: met or not, with the evidence.
- The decisions most worth questioning, with the alternative rejected.
- Every change to Xote itself.
- Open findings, and what is unfinished, faked or not verified.
