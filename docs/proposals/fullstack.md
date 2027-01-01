# Proposal: Fullstack Xote

| | |
|---|---|
| **Status** | Three designs were compared and reviewed, and **Design C is chosen**. The complete app runs in [`fullstack/`](../../fullstack/). Samples under Design C are shortened from the code; those under A and B were never built. |
| **Names** | It is called **Xote Live** now. Here it is "the kit", with the modules `Kit` and `KitServer`: read `Live` and `LiveServer`. |
| **Scope** | A proof of concept in its own directory, `fullstack/`. Two corrections to Xote were needed, see [Changes to Xote](#changes-to-xote). |
| **Decisions** | [`fullstack-decisions.md`](./fullstack-decisions.md) |
| **Reviews** | [`fullstack-reviews/`](./fullstack-reviews/) |

## Summary

The question is how to build a web app with Xote: declare UI, the data it
needs, the rules behind it, and share code between browser and server. Three
answers follow. They share a package layout, a contract style, a storage
boundary and a server shape. They differ in one thing, and most of the rest
follows from it: **who knows that data on a screen is out of date.**

| Design | Who knows | The client holds |
|---|---|---|
| **A. Contract and invalidation** | The server names stale topics; the client matches them to its cache | A cache of query results |
| **B. Shared log** | Nobody has to: both sides fold the same events | The events, and the folds over them |
| **C. Standing questions** | Nobody has to: the server answers the screen's questions again | The latest answers for the screen on show |

A and C are close relatives. They share the contract, the needs, the screens and
the storage, and differ in the freshness policy: C is A with one topic,
"everything". Only B is built differently.

The running example is a support desk with two bounded contexts, **Ticketing**
and **Accounts**, and the feature shown in full is "assign a ticket".

## Chosen: C

The server answers a screen's questions when it is opened, and again whenever
something may have changed. Both reviewers preferred it, for one reason: it
removes the work of deciding what is stale, where A moves it into topics and B
into folds and projections.

What it costs is server work for every command, which rules it out for a public
site with many writers. If that becomes the problem, the move to A's policy
changes the kit and adds a declaration per query, and leaves screens and rules
alone. B was rejected because lists, read permission and old events, which are
most of a support desk, are what it does worst.

Async work follows the requester's instruction that `Async` is the default. On
the client the open screen is one `Async` value over the location. Commands are
plain promises. [The pieces](#the-pieces) says why.

## Constraints

Each was checked against `xote@7.3.1`, `rescript@12` and Node 22, by the author
or in review 1b.

| Fact | What it means here |
|---|---|
| A package that is not in `dependencies` cannot be named: "The module or file Ticketing can't be found" | Dependency lists are a boundary the compiler enforces |
| `"public"` in `rescript.json` is **not** enforced: `Ticketing.Internal.hidden` compiles from a dependent package | Inside a package that may be depended on, a small check has to do it |
| A component body runs once, and a server render is synchronous. `Resource` and `Async` start no fetch in it | Data is loaded before the render, so a screen's needs must be readable without rendering it |
| `View.tracked`, which is what an `if` or `switch` in JSX compiles to, replaces its subtree when a signal it reads changes | A server push that replaces a data signal can destroy a half-typed form |
| `Computed.make(~equals)` does not prevent that. An effect behind a second computed still runs although nothing was recomputed, so a component in the block is rendered again (see [Changes to Xote](#changes-to-xote)) | Conditions must read a signal that is only written when the value differs |
| Keyed lists keep a row only if its item is the same object, and a decoded answer never is | The kit has to reuse equal objects, or every push rebuilds every row |
| Hydration adopts elements and keyed lists, and clears and renders again what is under an `if`, `switch` or `tracked` | The root cannot be a `switch`, and forms go outside conditions |
| `Async` keeps the previous value while fetching, settles only the latest fetch, and starts none on the server. `isPending` throws if the value has failed | Navigation is an `Async` value that never rejects |
| `Async.mutate` sets a value at once, but `Async.make` has already called its fetch | The first call returns the embedded data |
| `EventSource` closes for good, with no status, on anything but a 200 | Problems travel as messages on a 200 |
| `Router` state is one global signal | Safe on the server if set and used with no `await` between, and if nothing stays subscribed to it |
| An `Effect.run` in a component body **does** run during a server render, and nothing disposes of it. `View.onMount` does not run there | In code that renders, an effect goes inside `View.onMount` |
| A hydrated keyed row whose root is a component or a condition cannot be moved or removed | The root of a row is an element |
| `SSRState` state is one global registry | Not used. Only its `Codec` is, which is pure |
| `SSRState.generateScript` escapes `</script>` in lower case only, and `</SCRIPT>` passes through and ends the script element | Not safe for user text. Page data is embedded another way |
| The repository has no PPX binary, and building one needs OCaml. `xote@7.3.1` on npm brings binaries | Xote comes from this repository and the PPX from npm |
| The root `rescript.json` of a workspace needs the `jsx` setting, or the `xote` dependency itself does not compile | One line in the root config |
| Node 22 includes `node:sqlite`, marked experimental | A real storage adapter with no dependency |

## What the designs share

### Layout: packages are the boundary

Since decision 64 the app is in `fullstack/examples/desk`: `app/ui` is `shared` there, `app/server` is
`server`, and `contexts/` keeps its name. This document uses the paths from before.

```
fullstack/
  kit/shared/                  browser and server: contract, needs, screen, page
  kit/server/                  Request => promise<Response>, Node adapter
  kit/testing/                 a binding to node:test
  contexts/ticketing/shared/   domain rules, contract, screens
  contexts/ticketing/server/   answers, command handler, storage
  contexts/accounts/shared/    user and role, contract, sign-in screen
  contexts/accounts/server/    passwords, sessions, storage
  app/ui/                      routes, shell, browser entry
  app/server/                  main: the only wiring
```

Each directory is an npm workspace and a ReScript package with a namespace, so
code reads `Ticketing.Ticket.decide`. Two rules on the `dependencies` lists do
the work, and the compiler enforces both once the lists are right:

- **No `shared` or `ui` package lists a `server` package.** Browser code then
  cannot name server code: it is a compile error, not a bundling decision.
- **No context lists another context.** Where Ticketing needs to know who can
  be assigned, it takes a function; `app/server` passes one backed by Accounts.

A check script, run by the test command, covers what the compiler does not: the
two rules above, use of a context's modules beyond its declared public ones,
and the module list of the built client bundle.

It rejects `Effect.run` and `Effect.runWithDisposer` in `shared` and `ui`
packages outside `View.onMount`, for the reason in the constraints table.

It also refuses signals, maps, refs, and empty arrays and dicts at module level,
and one context's SQL that names another's table. It reads text and not types, so
it does not see a module-level record with a `mutable` field. It covers two things more. The domain modules are listed by name in its
configuration, and may refer only to each other and the standard library: no
`Signal`, no kit, no clock. And the bundle is searched for text that only
server code contains, because a module list would miss a value inlined by the build.

This is nine small packages. The cost is nine `rescript.json` files.

Xote itself is installed from this repository as `"xote": "file:.."`, with
`install-links=true` in `fullstack/.npmrc`. npm then packs a copy, so a change in
`src/` needs a new install. The PPX binary comes from the published package under
another name, `"xote-ppx": "npm:xote@7.3.1"`, and `ppx-flags` names
`xote-ppx/ppx/ppx`. A clone needs no OCaml. This was tried and compiles.

### Domain rules

Rules are pure functions in the `shared` package, because a form and an
optimistic update run them too. They import nothing but their context's other
domain modules. The time is passed in. A test calls a function and compares a value.

### Codecs

`SSRState.Codec.t<'a>`, which exists: `encode: 'a => JSON.t`,
`decode: JSON.t => option<'a>`. Records are written out by hand with dict
patterns. It is repetitive, visible, and reviewed like other code:

```rescript
let person = SSRState.Codec.make(
  ~encode=({id, name}) => JSON.Object(dict{"id": JSON.String(id), "name": JSON.String(name)}),
  ~decode=json =>
    switch json {
    | JSON.Object(dict{"id": JSON.String(id), "name": JSON.String(name)}) => Some({id, name})
    | _ => None
    },
)
```

### Storage

A context's `server` package declares what it needs from storage as a record of
functions, in its own words:

```rescript
type t = {
  find: string => promise<option<Ticket.t>>,
  list: (~visibleTo: Ticket.actor, Ticket.filter) => promise<array<Ticket.summary>>,
  update: (
    string,
    option<Ticket.t> => result<Ticket.t, Ticket.error>,
  ) => promise<result<Ticket.t, Ticket.error>>,
}
```

`update` takes the rule itself. The adapter reads the current value, runs the
rule and writes the outcome as one transaction. Two agents assigning at once
are therefore decided one after the other, and there is no version number to
carry or conflict error to handle. An adapter for a networked database may run
the rule again after a serialisation failure, which is allowed because it is
pure.

`list` takes who is asking, so a customer's list is restricted in the query and
could be paged.

There are two adapters, in memory and `node:sqlite`, and one test suite that
both pass. SQLite tables have ordinary columns and a list of migrations. The
wire codec is not reused for storage, so the two can change separately.

### Server

`Request => promise<Response>` with web-standard types, and a thin adapter for
Node's `http`. `main` builds the stores, passes them to the contexts, and gives
the results to the server. Sessions are an `HttpOnly`, `SameSite=Lax` cookie
holding a random token, and the session is looked up on every request and every
push. Every
`POST` must also carry this site's `Origin`. A failure that nobody expected is
logged with a reference, and the client gets the reference and nothing else. That
holds for the app's own form posts too, because the server runs them.

Signing in and out changes who is asking, so both are ordinary HTML form posts
to explicit routes and end in a full page load. Nothing one user loaded stays
behind in memory for the next one. Other open tabs notice through the stamp,
described in Design C.

### Routes

A function from a location to a screen, which matches on the segments of the
path. `App.screen` in Design C shows it. `Router` still owns the browser's
location and history. The server calls the same function with the URL of the
request, and a screen gets its location as an argument, never from
`Router.location()`.

---

## Design A: Contract and invalidation

Each operation is a contract value. A screen lists its queries. Rules return
events, events name the topics they touch, and a cache on the client refetches
what carries those topics. This is close to what a careful team builds today
with a typed RPC layer and a query cache.

### Assign a ticket

Rule, in `ticketing/shared/Ticket.res`:

```rescript
type event = Opened(draft) | Assigned(person) | Replied(message) | Closed

let assign = (ticket, ~agent: person, ~by: actor): result<array<event>, error> =>
  switch (by, ticket.status) {
  | (Customer(_), _) => Error(AgentsOnly)
  | (Agent(_), Closed) => Error(TicketClosed)
  | (Agent(_), Open) if ticket.assignee == Some(agent) => Ok([])
  | (Agent(_), Open) => Ok([Assigned(agent)])
  }

let evolve = (ticket, event) =>
  switch event {
  | Assigned(agent) => {...ticket, assignee: Some(agent)}
  | Closed => {...ticket, status: Closed}
  | Replied(message) => {...ticket, messages: [...ticket.messages, message]}
  | Opened(_) => ticket
  }
```

Contract, in `ticketing/shared/Api.res`. Topics are declared beside the query
that carries them:

```rescript
let ticketTopic = id => `ticket:${id}`

let ticket = Query.make(
  ~name="ticketing.ticket",
  ~input=Codec.string,
  ~output=TicketCodec.ticket,
  ~topics=id => [ticketTopic(id)],
)
let tickets = Query.make(
  ~name="ticketing.tickets",
  ~input=TicketCodec.filter,
  ~output=Codec.array(TicketCodec.summary),
  ~topics=_ => ["tickets"],
)
let assign = Command.make(
  ~name="ticketing.assign",
  ~input=Codec.tuple2(Codec.string, Codec.string), /* ticket, agent */
  ~error=TicketCodec.error,
)

let topicsOf = (id, event: Ticket.event) =>
  switch event {
  | Opened(_) => ["tickets"]
  | Assigned(_) | Closed => [ticketTopic(id), "tickets"]
  | Replied(_) => [ticketTopic(id)]
  }
```

Server, in `ticketing/server/TicketingServer.res`:

```rescript
let handlers = (~store: TicketStore.t, ~findAgent, ~actor) => [
  Handle.query(Api.ticket, async (viewer, id) => await readable(store, actor(viewer), id)),
  Handle.command(Api.assign, async (viewer, (id, agentId)) =>
    switch await findAgent(agentId) {
    | None => Error(Ticket.UnknownAgent)
    | Some(agent) =>
      let events = ref([])
      let saved = await store.update(id, current =>
        switch current {
        | None => Error(Ticket.NotFound)
        | Some(ticket) =>
          ticket
          ->Ticket.assign(~agent, ~by=actor(viewer))
          ->Result.map(decided => {
            events := decided
            decided->Array.reduce(ticket, Ticket.evolve)
          })
        }
      )
      saved->Result.map(_ => events.contents->Array.flatMap(event => Api.topicsOf(id, event)))
    }
  ),
]
```

Screen and button:

```rescript
let screen = id =>
  Screen.make(
    ~needs=Needs.both(Needs.ask(Api.ticket, id), Needs.ask(Api.agents, ())),
    ~view=page => <TicketDetail page />,
  )

let assign = Client.command(Api.assign)
<button
  disabled={Signal.get(assign.busy)}
  onClick={_ =>
    assign.run(
      (ticket.id, me.id),
      ~optimistic=cache =>
        cache->Cache.update(Api.ticket, ticket.id, t => {...t, assignee: Some(me)}),
    )}
>
  {"Assign to me"}
</button>
```

`run` posts the command. The response is `Ok(topics)`. The cache marks each
entry that carries one of them stale and refetches those on show. A
server-sent event stream carries the same topics to every other browser. The
optimistic change edits the cache, and a failure restores the entry's previous
value.

### Concepts to learn

Query, command, **event**, **topic**, needs, screen, **client cache**, **cache
key**, optimistic edit, denied, viewer, answer, handler, store. **Fourteen**, four
of which exist only for freshness.

### What it does badly

- **A wrong topic is silent.** Forget `"tickets"` in `topicsOf` and the list is
  stale until reload. No type or test notices unless someone thought of it.
- **Two round trips per command** as written: the command, then the refetch it
  caused. The server knows the topics, so it could answer the sender's stale
  queries in the response, as C does. Other browsers would still make two.
- **Topics say things.** `ticket:42` tells every subscriber that ticket 42
  changed. Filtering per viewer needs a second authorisation rule that must
  agree with the first.
- **An optimistic update names cache keys.** It has to know each query that
  shows the value. It could call the rule as C does, and would still have to say
  where to put the result, and restoring a snapshot can undo a push that arrived
  in between.
- The cache is a client-side store beside signals, which the brief rules out in
  spirit, however thin it is.

### What it does well

It costs the server least: small messages, and only what changed is read again.
Going back to a page is instant from the cache. It is familiar.

---

## Design B: Shared log

There is one source: an append-only log of domain events per ticket. The
server and the browser run the same `decide` and `evolve`. The client holds
the log of what is on screen and derives everything from it.

### Assign a ticket

Rule, in `ticketing/shared/Ticket.res`:

```rescript
type command = Open(draft) | Assign(person) | Reply(string) | Close
type event = Opened(opened) | Assigned(person) | Replied(message) | Closed({at: float})

let decide = (ticket: t, command, ~by, ~at, ~agents): result<array<event>, error> =>
  switch (command, by, ticket.status) {
  | (Assign(_), Customer(_), _) => Error(AgentsOnly)
  | (Assign(_), Agent(_), Closed) => Error(TicketClosed)
  | (Assign(agent), Agent(_), Open) =>
    agents->Array.includes(agent) ? Ok([Assigned(agent)]) : Error(UnknownAgent)
  | … /* the other commands */
  }
let evolve: (t, event) => t
```

Contract, in `ticketing/shared/Api.res`. One stream, with no queries:

```rescript
let stream = Stream.make(
  ~name="ticketing.ticket",
  ~key=Codec.string,
  ~command=TicketCodec.command,
  ~event=TicketCodec.event,
  ~error=TicketCodec.error,
  ~initial=Ticket.empty,
  ~decide=Ticket.decide,
  ~evolve=Ticket.evolve,
)

/* A list cannot be folded from one ticket. It is a second log, of summaries. */
let index = Projection.make(
  ~name="ticketing.index",
  ~from=stream,
  ~initial=[],
  ~evolve=TicketIndex.evolve,
)
```

Server. It is small, because the rule is in the stream:

```rescript
let streams = (~log: EventLog.t, ~actor) => [
  Serve.stream(Api.stream, ~log, ~actor,
    ~mayRead=(actor, ticket: Ticket.t) => Ticket.canSee(actor, ticket),
    ~redact=(actor, event) => Ticket.visibleTo(actor, event), /* option<event> */
  ),
  Serve.projection(Api.index, ~log, ~actor,
    ~mayRead=(actor, summary) => Ticket.canSeeSummary(actor, summary)),
]
```

Storage is not `update` but `append: (id, ~after: int, array<event>) =>
promise<result<unit, Moved>>`, with one `events(stream, seq, body)` table.

Screen and button:

```rescript
let screen = id =>
  Screen.make(
    ~needs=Needs.both(Needs.follow(Api.stream, id), Needs.follow(Accounts.staff, ())),
    ~view=page => <TicketDetail page />,
  )

let ticket = page.ticket /* Signal.t<Ticket.t>, the fold of confirmed and pending events */
<button onClick={_ => ticket->Stream.send(Assign(me))}> {"Assign to me"} </button>
```

`send` runs `decide` locally and shows the resulting events at once as pending.
The server decides again against its own log. It appends and broadcasts the
events, or it refuses, and the client drops the pending ones. Every other
browser receives the same event and folds it.

### Concepts to learn

Command, **event**, facts, **evolve**, **stream**, **sequence number**,
**projection**, **pending versus confirmed**, **redaction**, needs, screen,
denied, viewer, event log. **Fourteen.**

### What it does badly

- **Read permission is per event, and history is forever.** A customer who may
  see a ticket but not its internal notes needs `redact` to be right for every
  event type, including those already stored. A mistake sends history, not one
  field.
- **Event types never go away.** An event recorded in the first week must
  decode, and evolve, in every later client and server. A deploy meets old
  events and old clients at once.
- **Lists do not fold.** Each list, count or search is a projection to design,
  and either it runs on the server, which is a query again, or the client gets
  every summary.
- **The first load grows with age** until snapshots are added, which is another
  concept.
- **Rules need facts from outside the stream.** Without `agents` above, a client
  could write any name into a permanent log. The list has to reach both sides,
  which is a second mechanism beside the stream, and the client's copy may be
  stale.

### What it does well

Optimism costs nothing to write. Updates are tiny. The log is an audit trail,
and offline work becomes possible. For a collaborative editor it would be the
first choice.

---

## Design C: Standing questions

A screen is a question, and the server keeps answering it for as long as the
screen is open. The client never decides that something is stale. It has the
latest answers and nothing else. After a command, the server answers the
questions again: in the command's own response for the sender, and down an open
stream for everyone else.

The code below is that of `fullstack/`, shortened.

### Assign a ticket

**Rule**, in `ticketing/shared/Ticket.res`. It returns the new ticket, not
events:

```rescript
type person = {id: string, name: string}
type actor = Agent(person) | Customer(person)
type status = Open | Closed

type draft = {subject: string, text: string}
type action = OpenNew(draft) | Assign({agentId: string}) | Reply({text: string}) | Close
type command = {ticketId: string, action: action} /* the browser makes the id of a new ticket */

type field = Subject | Text | ReplyText
type error =
  | Invalid(array<(field, string)>)
  | NoSuchTicket
  | TicketClosed
  | AgentsOnly
  | UnknownAgent
  | AlreadyAssigned
  | CustomersOnly
  | BadId
  | AlreadyExists

/* What a rule needs to know besides the ticket. */
type facts = {by: actor, at: float, agents: array<person>}

let canSee = (ticket, actor) =>
  switch actor {
  | Agent(_) => true
  | Customer({id}) => ticket.customer.id == id
  }

let decide = (current: option<t>, {ticketId, action}, facts): result<t, error> =>
  switch (current, action) {
  | (_, OpenNew(draft)) => openNew(current, ticketId, draft, facts) /* the same draft again is fine */
  | (None, Assign(_) | Reply(_) | Close) => Error(NoSuchTicket)
  | (Some(ticket), _) if !canSee(ticket, facts.by) => Error(NoSuchTicket)
  | (Some({status: Closed}), Assign(_) | Reply(_) | Close) => Error(TicketClosed)
  | (Some(ticket), Assign({agentId})) =>
    switch (facts.by, facts.agents->Array.find(agent => agent.id == agentId)) {
    | (Customer(_), _) => Error(AgentsOnly)
    | (Agent(_), None) => Error(UnknownAgent)
    | (Agent(_), Some(agent)) if ticket.assignee == Some(agent) => Error(AlreadyAssigned)
    | (Agent(_), Some(agent)) => Ok({...ticket, assignee: Some(agent), updatedAt: facts.at})
    }
  | (Some(ticket), Reply({text})) => … /* replyProblems, then a message more */
  | (Some(ticket), Close) => Ok({...ticket, status: Closed, updatedAt: facts.at})
  }
```

The third case is the read rule. A stranger gets the same `NoSuchTicket` for a
foreign ticket as for one that does not exist, whatever the command.

**Contract**, in `ticketing/shared/Api.res`. A query is a value, because each
has its own answer type. All commands of the context are one value, because
`command` is already a variant:

```rescript
let ticket: Query.t<string, Ticket.t> = {
  name: "ticketing.ticket",
  input: Codec.string,
  output: TicketCodec.ticket,
}
let tickets: Query.t<Ticket.filter, array<Ticket.summary>> = …
/* {me: actor, agents: array<person>}. `agents` is empty for a customer. */
let people: Query.t<unit, Ticket.people> = …

let commands: Commands.t<Ticket.command, Ticket.error> = {
  context: "ticketing",
  command: TicketCodec.command,
  error: TicketCodec.error,
}
```

Codecs, in `TicketCodec.res`. A variant is an object with a `type`. `Kit.Codec` is
`SSRState.Codec` with `unit`, `named`, `parse` and `print` added. `encode` takes the
whole record apart, and a pattern that omits a field is a compile error, so a
field is sent or withheld on purpose:

```rescript
let action = Codec.make(
  ~encode=action =>
    switch action {
    | Ticket.Assign({agentId}) =>
      JSON.Object(dict{"type": JSON.String("assign"), "agentId": JSON.String(agentId)})
    | Close => JSON.Object(dict{"type": JSON.String("close")})
    | … /* openNew, reply */
    },
  ~decode=json =>
    switch json {
    | JSON.Object(dict{"type": JSON.String("assign"), "agentId": JSON.String(agentId)}) =>
      Some(Ticket.Assign({agentId: agentId}))
    | JSON.Object(dict{"type": JSON.String("close")}) => Some(Close)
    | …
    | _ => None
    },
)

let error = Codec.make(
  ~encode=error =>
    switch error {
    | Ticket.TicketClosed => JSON.String("ticketClosed")
    | Invalid(messages) => JSON.Object(dict{"invalid": fieldMessages.encode(messages)})
    | …
    },
  ~decode=…,
)
```

The compiler checks that `encode` covers every case, and not that `decode`
does. Each codec therefore has a round-trip test over one value per case.

**Server**, in `ticketing/server/Service.res`. A new command changes
nothing here:

```rescript
let make = (
  ~store: TicketStore.t,
  ~agents: unit => promise<array<Ticket.person>>,
): Server.context<Ticket.actor> =>
  Server.context(
    ~answers=[
      Server.answer(Api.ticket, async (by, id) =>
        switch await store.find(id) {
        | Some(ticket) if Ticket.canSee(ticket, by) => Ok(ticket)
        | _ => Error(NotFound)
        }
      ),
      Server.answer(Api.tickets, async (by, filter) => Ok(await store.list(~visibleTo=by, filter))),
      Server.answer(Api.people, async (by, ()) =>
        switch by {
        | Ticket.Agent(_) => Ok({Ticket.me: by, agents: await agents()})
        | Customer(_) => Ok({Ticket.me: by, agents: []})
        }
      ),
    ],
    ~commands=Server.commands(Api.commands, async (by, command) => {
      let facts: Ticket.facts = {by, at: Date.now(), agents: await agents()}
      await store.update(command.ticketId, current => Ticket.decide(current, command, facts))
    }),
  )
```

`by` is always somebody: the server denies a visitor before it calls either.

**Storage**, the SQLite adapter's `update`:

```rescript
update: async (id, rule) => {
  db->exec("BEGIN IMMEDIATE") /* and PRAGMA busy_timeout when the file is opened */
  try {
    let decided = rule(read(db, id))
    switch decided {
    | Ok(ticket) => write(db, ticket)
    | Error(_) => ()
    }
    db->exec("COMMIT")
    decided
  } catch {
  | error =>
    db->exec("ROLLBACK")
    throw(error)
  }
}
```

**Screen and button**, in `ticketing/shared/TicketDetail.res`:

```rescript
type data = {ticket: Ticket.t, people: Ticket.people}

let decide = (data, action, ~at) =>
  Ticket.decide(
    Some(data.ticket),
    {ticketId: data.ticket.id, action},
    {by: data.people.me, at, agents: data.people.agents},
  )

/* The page's data as it will be if the server agrees. */
let assume = (data, action, ~at) =>
  switch decide(data, action, ~at) {
  | Ok(ticket) => {...data, ticket}
  | Error(_) => data
  }

module Assign = {
  @xote.component
  let make = (~page: Page.t<data>, ~heading) => {
    let {ticket, people} = Signal.peek(page.data)
    let me = Ticket.personOf(people.me)
    let action = page->Page.action(Api.commands)
    let canAssign = (data, agent: Ticket.person) =>
      decide(data, Assign({agentId: agent.id}), ~at=0.)->Result.isOk
    let isForMe = page->Page.select(canAssign(_, me))
    let assign = agentId => {
      let what = Ticket.Assign({agentId: agentId})
      let at = Date.now()
      action.run({ticketId: ticket.id, action: what}, ~assume=assume(_, what, ~at))
      keepFocus(heading)
    }
    <div>
      {if Signal.get(isForMe) {
        <TicketForm.Button label="Assign to me" state=action.state onClick={() => assign(me.id)} />
      } else {
        View.null()
      }}
      … /* a form with a select of the other agents, which calls `assign` too */
      <Outcome state=action.state refused=TicketText.error />
    </div>
  }
}

module Content = {
  @xote.component
  let make = (~page: Page.t<data>) => … /* title, messages, <Assign page heading />, reply form */
}

let screen = id =>
  Screen.make(
    ~title=data => data.ticket.subject,
    ~needs=Needs.both(Needs.ask(Api.ticket, id), Needs.ask(Api.people, ()))->Needs.map(
      ((ticket, people)) => {ticket, people},
    ),
    ~view=page => <Content page />,
  )
```

The rule appears once and does three jobs: it decides on the server, it hides
the button when the answer would be no, and it is the optimistic update. After
"Assign to me" worked, the answer is `AlreadyAssigned`, so the button goes away.

### The app: one value, two mains

`app/ui/App.res` says what the app is. Both processes start from it:

```rescript
let screen = (location: Router.location) =>
  switch Location.segments(location) {
  | [] | ["tickets"] => Shell.frame(TicketList.screen(TicketUrl.filterOf(location)))
  | ["tickets", "new"] => Shell.frame(NewTicket.screen)
  | ["tickets", id] => Shell.frame(TicketDetail.screen(id))
  | ["sign-in"] => SignIn.screen(~next=…, ~failed=…) /* from the query string */
  | _ => Kit.Screen.denied(NotFound) /* shown by `denied` below, with status 404 */
  }

let app: Kit.App.t = {
  screen,
  denied: Shell.denied, /* Denied.t => Screen.t, for NotFound and Failed */
  signIn: location => `/sign-in?next=${encodeURIComponent(location.pathname ++ location.search)}`,
}
```

`Shell.frame: Screen.t => Screen.t` is one call of the kit's `Screen.frame`,
which puts a view with needs of its own around a screen:

```rescript
let frame: (Screen.t, ~needs: Needs.t<'data>, ~view: (Page.t<'data>, View.node) => View.node) => Screen.t
```

The two are neighbours and not nested: each has its own page over the same
answers, and neither sees the other's data. Nothing is added to a screen that
`App.screen` does not show.

The browser's whole `main`, `app/ui/Main.res`:

```rescript
Client.start(App.app)
```

The server's parts meet in one function, `app/server/Wiring.res`. `Main.res` calls
it with SQLite; the tests call it with storage in memory and no socket:

```rescript
let config = (~accounts, ~sessions, ~tickets): Server.config<Accounts.User.t> => {
  let accounts = AccountsServer.Service.make(~store=accounts, ~sessions)
  let ticketing = TicketingServer.Service.make(
    ~store=tickets,
    ~agents=async () => (await accounts.agents())->Array.map(personOf),
  )
  {
    app: Desk.App.app,
    assets: "app/ui/dist",
    session: accounts.session,
    contexts: [accounts.context, ticketing->Server.actingAs(actorOf)], /* a user to an actor */
  }
}
```

This is the second version. [The server API, revised](#the-server-api-revised) says
what it replaced.

Signing in and out are not commands but forms, `Server.publicPost`. One that gives `Ok`
tells every open screen to look again.

Two answers for one query stop the process when it starts. A query without one
fails when it is asked, and the log says `No answer for the query
"ticketing.people"` and what to add where. A test opens every screen of the app.

### From click to storage and back

| Step | Where |
|---|---|
| 1. Click runs `action.run({ticketId, action: Assign(…)})` | `TicketDetail.Assign` |
| 2. The assumption is added; `page.data` shows the assignee | `kit/shared/Page` |
| 3. `POST /_command`, with the command encoded by `TicketCodec.command` | `Client.connection` in `kit/shared` |
| 4. The server checks origin and stamp, and that somebody is signed in | `kit/server/Server`, made in `app/server/Wiring` |
| 5. The commands of `ticketing` decode it, and the context reads the facts | `TicketingServer.Service.make` |
| 6. `store.update` runs `Ticket.decide` in a transaction and writes the row | `TicketStore.sqlite`, `Ticket.decide` |
| 7. The revision goes up; the sender's questions are answered; other streams are told | `kit/server/Server`, `kit/server/Live` |
| 8. The browser drops the assumption and applies the answers in one batch | `kit/shared/Page` |
| 9. Every other open screen gets its answers from its stream | `Server`, then `Client`, then `Page` |

The kit is crossed between steps 2 and 5, by the names `Api.commands` and
`"ticketing"`. A search for `Assign` finds steps 1, 3 and 6.

### The pieces

**Needs** are a plain value, so a test can compare `needs.questions` and a
composition of needs never waits in sequence:

```rescript
type question = {query: string, input: JSON.t}
type t<'a> = {questions: array<question>, read: Answers.t => result<'a, Denied.t>}

let ask: (Query.t<'input, 'output>, 'input) => t<'output>
let both: (t<'a>, t<'b>) => t<('a, 'b)>
let map: (t<'a>, 'a => 'b) => t<'b>
let none: t<unit>
```

One need cannot depend on the answer to another. That is the guarantee against
waterfalls and also the limit: such a need becomes one query on the server. Two
needs that ask the same question ask it once. Questions of one set are read in
parallel, so they can disagree for a moment, until the next push.

**Three URLs** belong to the kit:

| Request | Answer |
|---|---|
| `GET` any page | Finds the screen, awaits the answers to its questions in parallel, renders synchronously, and embeds the answers in the page |
| `GET /_live?stamp&questions` | Server-sent events, always with status 200. The first message is the answers; then all of them again after each change |
| `POST /_command` `{stamp, context, command, questions}` | `{result, answered: {revision, answers}}`: the outcome, and the sender's screen answered again. Status 422 for a refusal, 401, 404 or 500 when denied, 409 out of date, 400 or 500 with a reference for a fault. A body over the server's limit is the exception: plain text, with status 413 |

A stream's messages are `answers` and `stale`. A denial is one of the answers.
Out of date is a message and not a status, because `EventSource` reveals nothing about a response that is not a 200, and gives up
on it. A comment is sent every 20 seconds as a heartbeat. If the browser still
gives up (`readyState` is `CLOSED`, as after a proxy's 503), the client opens a
new stream after two seconds. A request may ask at most 20 questions.

**The open screen is one async value.** `Async` is Xote's way of doing async
work, and on the client the kit needs it once:

```rescript
let client = ref(None)
let shown = Async.make(() => {
  let location = Signal.get(place) /* the location without its hash */
  switch client.contents {
  | Some(client) => Signal.untrack(() => openLocation(client, location)) /* opens the stream; resolves with its first message */
  | None => Promise.make((_, _) => ()) /* the first run */
  }
})
let first = … /* made from the answers embedded in the page */
Async.mutate(shown, first) /* ready at once, so hydration sees the data and nothing is fetched */
```

Going back before the next screen has arrived gives the one still on show, as it
is, with what was typed in it.

Around it, a screen that was asked for is in one of three phases:
`Fetching(first)`, `Showing(opened)` or `Over`. Whatever arrives, by stream or in
a reply, goes through one function, `show`, which looks at the phase. `Over`
takes nothing, so nothing is written to a screen that was left.

A change of the hash alone opens nothing: it is a place on the same screen.

What `Async` promises is what navigation needs. While the next screen loads, a
read gives the previous one, so the old screen stays. Only the latest location
settles. `Async.isPending(() => Signal.get(shown))` is `Loading`.

`openLocation` never rejects, also when `App.screen` throws. A denied answer resolves with the app's `denied` screen,
or goes to the sign-in page. If another screen is already on its way, a denial
only closes the stream. A server out of reach leaves it pending, with the
status `Offline`, until a stream gets through. `Async` does not tell a fetch
that it was superseded, so the kit closes the previous stream itself. Loading,
refreshing and live updates are one mechanism: the first message of the stream
is the load, and after hydration it covers whatever changed since the render.

What `Client` does to the browser (streams, posts, timers, visibility, title,
reloading) is a record of functions, `Browser.t`. `Client.start` passes the real
one. The tests pass one made by hand, so the order of events is theirs to choose
and no DOM is needed.

**Commands are not async values.** They are plain promises, started by an event
handler. A computed runs again when a dependency changes, or when an error
boundary retries it, and not at all if nobody reads it. That is right for a
question and wrong for an instruction. On the server `Async` starts no fetch
either, so the kit awaits the answers before it renders, and a screen there only
ever sees settled data.

**The root** is a `View.For` with one row, keyed by the opened screen, whose row
is a plain `<div>`. Hydration adopts a keyed list, where it clears and renders
again what is under an `if` or `switch`. So the screen's elements survive
hydration. Conditions *inside* a screen are still rebuilt once at hydration, and
text typed there before that moment is lost. **Forms go outside conditions**;
where one must disappear, use `hidden`. **And do not hide a message for the
reason it reports**: the reply form stays while it holds text or a refusal, also
when the ticket has been closed. Its field is read-only while `Sending`, so what
is cleared afterwards is exactly what was sent.

**Page** is what a view receives:

```rescript
type t<'data> = {
  data: Signal.t<'data>, /* latest answers, with pending assumptions applied */
  status: Signal.t<Connection.status>, /* Settled | Loading | Offline | Outdated */
  … /* internal */
}
let select: (t<'data>, 'data => 'b) => Signal.t<'b>
let action: (t<'data>, Commands.t<'command, 'error>) => Action.t<'data, 'command, 'error>
```

`data` is `pending->Array.reduce(answers, (data, assume) => assume(data))`.
When a command settles, its assumption is removed and the new answers are
applied in one batch. The assumption goes even when those answers cannot be
shown, because one failed or a newer set is already there. A refusal therefore needs no rollback code, and a push
from someone else in between is kept. One duty falls on the author: an
assumption can meet data that already includes it, so it must be harmless
twice. Rules that set a value are; adding a reply is not, so replies are not
optimistic.

**A push changes only what changed.** Decoded answers are always new objects,
and Xote compares by identity. Before anything is written, the kit replaces
every part of the new data that equals a part of the old with the old object,
down to array items, which are matched by content and not by position. An
unchanged answer then writes nothing, and an unchanged row keeps its element,
focus included. A row that did change is rebuilt.

`select` is a value read out of the data that changes only when it differs. It
exists because an `if` or `switch` in JSX rebuilds its content whenever a signal
in its condition is written. **Read text from `page.data`, and conditions from a
`select`**, and select the value itself: `switch Signal.get(assignee) {
| Some(person) => … }`. When answers arrive, one batch writes every select of
every page of the screen, the frame's included, and then every `data`. A select
is dropped with the component that made it. So a condition closes before the text inside it sees data it cannot
handle, and there is no effect copying one signal into another. This rule is not
enforced, and breaking it wipes a half-typed form at the next push.

**Action** is one button's or form's line to the server:

```rescript
/* Connection.problem */
type problem =
  | Unreachable /* no response; it may have been carried out */
  | Outdated /* the app or the person signed in has changed; not carried out */
  | Denied(Denied.t) /* also a fault: `Failed`, with the reference in the server's log */
type state<'error> = Idle | Sending | Done | Refused('error) | NotDone(problem)
type t<'data, 'command, 'error> = {
  state: Signal.t<state<'error>>,
  run: ('command, ~assume: 'data => 'data=?, ~onDone: unit => unit=?) => unit,
}
```

The commands of one action are sent one at a time, in order. One given while
another is on its way shows its assumption at once and waits. The same command as
the one just before it is not sent again, so a double click is harmless. `state`
is `Sending` until all have settled, and then `Done`, or what the last failure
was. A refusal stops nothing; without a reply, or after a fault, those that wait
are dropped. (`run` used to do nothing while `Sending`. A vote that is changed
quickly was lost that way, without a word: review 5c.) `onDone` runs after the answers are applied,
unless the person has left the screen or asked for another one, and is where a form clears its draft or `NewTicket` goes to the new ticket. The
kit's `Outcome` component shows a problem in one wording for the whole app, and
takes the context's own function for `Refused`. After `Unreachable` it says that
the change may have been made, and the stream shows the truth once it is back.
Repeating `OpenNew` is then safe, because the ticket has the same id. If the
command succeeded but answering failed, the result is still `Done`, and the
failed answer arrives as any other failed answer.

**Order.** A set of answers carries a revision: a random id of the process and a
number, read before the answers are and raised after each successful command and
each form that changed something.
The browser ignores a lower number from the same process and accepts any number
from another one. A response to a command whose screen has since been left is
dropped, except for its result.

**Rounds.** Per stream there is at most one round of answering in progress and
one waiting. Twenty commands in a burst cost a stream two rounds, not twenty.
No code counts them: the response's stream asks for one message at a time, and a
message is the answers of that moment.

**Stamp.** Each page carries a stamp of two parts: the hash of the client
bundle, which includes the contract, and a hash of the viewer's identity and
role. Every stream and command sends it back. The server works it out again for
each request **and each push**, by looking up the session again. If they differ
the answer is `stale`, with which of the two it was, and nothing else is sent or done:

| What changed | Then |
|---|---|
| The viewer: signed out, signed in as someone else in another tab, or given another role | The page reloads at once, so nobody's data stays on show |
| The build: a deploy | The shell says so and has a "Reload" link, drafts are kept, and the next navigation is a full page load, also when it is the one that finds out |

There is no attempt at compatibility between versions. Sign-in, sign-out and
other changes in Accounts are not commands but forms, and one that gives `Ok`
starts a round for every stream. A tab that is being left for another page
closes its own streams first, or the news of its sign-out would overtake it.

**A failed answer does not take the screen away.** On a page load it gives the
`Failed` screen. In a push, what is shown stays, typed text included; the status
says `Offline`, until an answer comes, and the client asks again every two seconds.

**One place for each state.**

| State | Defined by |
|---|---|
| First load | Nothing: the page arrives rendered |
| Loading the next screen, offline, outdated | The shell, once, from `page.status` |
| Empty | The screen's own `switch` on its data |
| Refused command | `Refused(error)`, in the context's words, next to the button or form |
| Command not answered, denied or failed | `Outcome`, once |
| Denied, not found, or failed on a page load | `App.app`, once, with a status code on a page load |

**Forms.** Text is a signal made in the component body. Binding a field's `value`
to it would empty the field at hydration, so `TicketForm.Field` connects the two
in `View.onMount`: first it reads what is in the field by then, and from there on
each follows the other. `Ticket.draftProblems: draft => array<(field, string)>`
is part of the domain. After the first attempt to send, the form shows its
messages as the user types, and `decide` calls the same function on the server.
Every button that sends a command is a `TicketForm.Button`. It is disabled until
the page is live, since nobody else could receive the form. While a command is on
its way it is only marked `aria-busy`: it still works, and a disabled button would lose the focus. A search is a plain `GET` form and works without a script.

**Embedding.** Answers go in `<script type="application/json">` with every `<`
written as `\u003c`. It is data and never executes, so the page has a
Content Security Policy with no inline script. It must allow style *attributes*,
because Xote writes `style="display: contents"` around its blocks.

**When a value does not decode**, the side that failed logs the query or context
name and the JSON. For a command, or the request for a stream, that is a 400 with
a reference. For a question it is a `Failed` answer. The stamp makes it a bug in a codec, not a version problem.

### Concepts to learn

Query, commands, facts, needs, screen, page, select, action, assumption, denied,
viewer, answer, handler, store. **Fourteen**, none of which is about staleness.
Revision, stamp and stream are inside the kit. A newcomer adding a feature to an
existing screen meets six: the action variant, its codec, `decide`, `page`,
`select` and `action`.

### What it does badly

- **Every successful command answers every open screen again**, in full, and
  mostly to say nothing new. The cost of a command is open streams × questions
  per screen. At 200 streams and 2 questions that is 400 reads, whatever the
  command touched. Review 1b measured 31 ms per command at 200 streams and 55 ms
  at 500, with a fast store. It suits an internal tool and not a public site with
  many writers. The way out is to let an answer say which contexts it reads from,
  which is Design A's risk in a coarser form.
- **A change made outside a command or a form**, such as by a timer or another
  program, is shown to nobody until the next one. That is the one way left to
  show stale data without noticing, and the kit has no call for it.
- **One process.** The revision and the list of streams are in memory. A second
  process needs a publish mechanism, connected to `Live.raise`, and revisions
  that compare across processes.
- **Two rules come from Xote and not from the model**: effects in rendering code
  go inside `View.onMount`, which the check enforces, and the root of a keyed row
  is an element, which nothing enforces.
- **The `select` rule and the form rule are conventions.** The check catches an
  `if` or `switch` that reads `page.data` itself, and not one that does so through
  a helper. A browser test covers the app's own screens.
- **Scroll position on going back is wrong.** `Router` scrolls when the location
  changes, while the old screen is still showing. Going forward likewise jumps
  to the top a moment early. The kit does not correct this.
- **No cache.** Going back asks again. The old screen stays meanwhile.
- **A connection per visible tab.** Over HTTP/1.1 a browser allows six per host,
  and the seventh visible tab does not even load. The client closes the stream
  while a tab is hidden. A proxy that buffers long responses breaks navigation as
  well as updates.
- **Questions travel in a URL.** Node refuses one above roughly 16,000 characters.
- **Nothing but links, sign-in and searching works before hydration**, or without
  JavaScript.
- **Changing a filter replaces the screen**, so a search box that navigates as
  one types would lose focus.
- **A deploy interrupts everyone with a form open**: they can finish typing, but
  must reload before sending, and the draft does not survive that.
- **A failed decode names the query and not the field.**
- **Nothing limits the streams.** Review 2a opened 400 without signing in.
- **A stream that can never work is asked for every two seconds for ever**, such
  as one whose address is too long, and the page says that the server cannot be
  reached or is in trouble, which is all it knows.
- **One slow thing stops the whole process.** `node:sqlite` waits for a locked
  file synchronously, up to its `busy_timeout`, and so does hashing a password.
- **An open page does not notice that its session has expired** until the next
  change of any kind.
- **An id that is taken can be told from a free one** by sending `OpenNew` with
  it. Ids of new tickets are 128 random bits, so this is accepted. Of an id with
  another form, as in the example data, nothing can be told.

### What it does well

There is no topic to get wrong. Reading the server's code says exactly what a
browser can see. Tracing a click is a search for one constructor.

---

## The eight questions

| | A | B | C |
|---|---|---|---|
| **1. Contract** | One value per operation: name and codecs, used by both sides | One value per stream: codecs plus `decide` and `evolve` | One value per query, one per context for commands |
| *Versions differ* | Same as C | Old events must decode forever; the rest as C | The stamp differs: `Outdated`, then a reload |
| **2. Data needs** | An applicative `Needs` value; SSR fills the cache, then renders; navigation fetches in parallel | `Needs.follow`; SSR sends the events so far and folds them; navigation opens the next stream | An applicative `Needs` value; SSR answers it before rendering; the stream's first message answers it on navigation |
| **3. Freshness** | Events to topics to refetch. Costs correctness of topics | The event is the update. Costs redaction and history | Answer again. Costs server work |
| **4. UI** | Screen with `needs` and `view`; states as C, plus stale-while-refetching | As C, plus pending events | See the table under "One place for each state" |
| **5. Logic** | Pure functions in `shared`; import nothing outside the context's rules; tested as values | Same | Same, with one function per context |
| **6. Server** | List of handlers; `Request => promise<Response>` | List of streams; the same shell | Lists of answers and handlers; the same shell |
| **7. Sharing** | Dependency lists, then a check of the bundle | Same | Same |
| **8. Persistence** | Record with `update` | Record with `append` | Record with `update` |

Authorisation in A and C is a rule about acting, inside the domain function, and
a rule about seeing, `canSee`. The answers apply `canSee`, and so does the first
case of `decide`. B needs both, and one more for each event.

## Principles

| Principle | A | B | C |
|---|---|---|---|
| **1. Nothing hidden** | Mostly. The link from a command to a screen update goes through topic strings | Good. The fold is ordinary code | Good. The update has no link to follow because everything is answered. The stream itself is inside the kit |
| **2. Simplicity** | A cache and topics to keep right | Few lines, several hard ideas | No cache, no topics. Two rules about conditions to remember |
| **3. Functional core** | Good. Events leave the store callback through a `ref` | Best. The core is the whole program | Good. The new state is the result, and *what happened* is not recorded |
| **4. Domain boundaries** | Good. Topics invite one context to listen to another's | Weak on reads. Projections want events of other contexts | Good. Contexts meet only as functions passed in `main` |
| **5. Legible** | A search finds the handler; the refetch needs the topic map | A search finds `decide`; redaction is elsewhere | A search for `Assign` finds rule, codec, button |
| **Not wanted list** | The cache comes close to a client store | The local log is a client store | Nothing on the list |

## Claims, and what is still unproven

Review 1b tried the riskiest in throwaway code. Held: the package boundary;
600 concurrent renders with no mix-up; `update` on `node:sqlite`; the types of
Design C; `select` keeping typed text and focus through a push; 3,000 random
orders of pushes, responses and refusals all ending in the server's state; and
the cost above. What failed is corrected in this version.

The vertical slice settled the five that were open:

| Claim | Result |
|---|---|
| Reusing equal parts keeps the focus in a list row through a push | Holds, also when another row moves to the top. 1.1 ms for 1,000 rows, 2.4 ms for 2,000 (Node, one machine) |
| Selects written before `data` behave in a real page as on bare signals | Holds on the app's screens |
| The one-row root keeps the same elements through hydration | Holds: the screen, heading, form field and message rows are the same nodes, and text typed before hydration stays |
| A changed viewer reloads the right tab | Holds for signing out in another tab. That it reloads *once* was not measured. Review 2a then saw one reload, 5 times of 5. The `Outdated` path is now tested in a browser, with a made-up message in place of a real deploy |
| A stream reopens after a restart, and the new process id is accepted | Holds |

The claims about A (that a test can catch a wrong topic) and B (that `redact`
can be tested completely) were not tried.

## What the slice taught

"Assign a ticket" runs end to end in `fullstack/`. The model survived: no concept
was added or removed. These things were wrong or missing here, and the text above
now says what the code does.

- **A fault was treated as an answer.** `Failed` in a push replaced the screen,
  and with it a half-typed reply. It now keeps the screen and asks again.
- **A denied screen kept its stream**, which would have gone on answering a
  question nobody could see. It is now closed.
- **The wiring could not be tested** while it was inside `main`. It is a function
  that takes its stores.
- **Accounts and the server need each other**, which the `main` shown here hid by
  passing `changed` at each call. It was a `ref` in `Wiring`, and is gone since the
  server takes the app's routes and hands them `changed`.
- **`select` belongs around every condition, and not around `hidden`.** An
  attribute can read `page.data` directly without rebuilding anything.
- **A stream may overtake a response.** Another person can see a change before the
  sender's own response is back. The order of revisions makes this harmless, but
  a test must wait for each side by itself.
- **The button that assigns disappears when it works, and the keyboard focus goes
  with it** to the top of the document. `TicketDetail.keepFocus` now moves it to
  the heading. When somebody else's change removes the button, it is still lost.
- **A bound field loses what was typed before hydration.** The design kept drafts
  in signals and bound `value` to them. The node stays the same, and the signal
  writes its empty text into it. The form now reads the field before anything writes to it.
- **The PPX cannot compile an interface file.** With `xote-ppx` 7.3.1 any `.resi`
  in a package that uses the PPX fails with `End_of_file`. The kit has its
  interfaces because it does without `@xote.component`. The contexts have none, so
  what a *module* hides there is up to the `public` list and the check.
- **The check needed its own tests.** It reads source text, so it finds mistakes
  and not intent. Each rule has a planted violation that it must catch.
- **The client kept one fact in six places.** Which screen is open was spread over
  five fields and the `Async` value. They disagreed, so "Loading" was never shown
  and a denied screen could cancel a navigation. It is one variant now.
- **A form can hide the reason it failed.** The reply form was hidden for a closed
  ticket, and with it the message that the ticket was closed.
- **Tests that pass prove little until something is broken on purpose.** Ten
  mutations of the kit went unnoticed. Each new test was checked against the
  fault it is meant to find.
- **The kit is larger than the feature.** 2,060 lines with interfaces after the
  slice, 1,889 with the complete app, which added nothing to it. What went:
  interfaces that repeated a whole file, and three functions with one caller or
  none. The whole client is about 27 kB gzipped, Xote included.

## What the complete app taught

- **The model held for the rest**: a form with validation, a list with
  filters, and two roles needed no new concept and no change to the kit.
- **A filter exists twice**, in `Ticket.matches` and in SQL. The store's contract
  test compares the two for every combination. The text is matched outside SQL,
  because SQLite ignores the case of the letters a to z only.
- **"Forbidden" is not one thing.** A foreign ticket is not found, a command is
  refused in the context's words, and an agent at `/tickets/new` gets the screen
  with a sentence instead of the form, with status 200. The kit needs no case
  for it.
- **A form that several components share is the context's own.** `TicketForm` has
  the field and the button. It is not in the kit, because a second context would
  have to show first that it wants the same.

- **Leaving is not only a matter of the screen that is left.** A command that
  finished late took its sender away from the screen they had gone to, because
  `onDone` ran in any case. The kit decides that now, for every form.
- **A guard on one form is no guard.** One form was off before hydration and two
  buttons and a form were not. One button component is used for all of them now.
- **Isolation has to be proven on every path.** The tests covered page loads, and
  an answer shared between two people's *streams* passed all of them.
- **What the compiler checks in a codec is half of it.** `encode` could forget a
  field without a word. Warning 9, as an error in codec files, closes that half.

There is a ninth package, `kit/testing`: a twelve-line binding to `node:test`.

## The server API, revised

The person who asked for this work found that an app had to wire too much to get
a server. They were right: the support desk wrote its own HTML document, file
serving, cookies and `Secure` flag, a "signed in?" check in each context, an
origin check in each form, and a call to `changed()` that nobody would miss until
a screen stayed old. None of it was about support desks. An app now says three
things: which app, who is asking, and which contexts.

| Lines of code | Before | After |
|---|---|---|
| `app/server`, without the example data | 142 | 35 |
| The two `Service.res` | 164 | 72 |
| `AccountsStore.res` | 120 | 89 |
| The Vite configuration | 36 | 7 |
| **What an app writes** | **462** | **203** |
| `kit/server` | 675 | 1,108 |

The kit grew by more than this one app lost. That is worth it only if there is a
second app, and `examples/minimal` is one: its whole server is 22 lines.

**What was traded.** "Nothing hidden" comes before simplicity, and more now
happens that an app's code does not mention. Three things keep that acceptable.
Every default is an ordinary function call below `Server.start`, so
go-to-definition reaches it; the README lists all of them in one table; and
nothing is found by a file's name or by importing it. What a default cannot
decide stays written out: who may see what, which storage, and how one context's
user becomes another's.

**What became safer.** The checks an app could forget are now what happens when it
says nothing. `Server.publicAnswer` has to be written to let a visitor in.

## Changes to Xote

The reviews found three faults that any server-rendered app can meet. The
requester allows a fix where a fault blocks this work, and review 1c tried each
one. **X1 is made.** X2 and X3 have a natural way round them, so they are
listed under [Observed, not proposed](#observed-not-proposed). The first newcomer
test found a fourth, **X4, which is made too**: review 4b agreed.

### X1. A block that was empty on the server never appears after hydration

- **Problem.** `{if Signal.get(shown) {<X />} else {View.null()}}` renders two
  markers with nothing between them. `Hydration` takes the parent from the first
  node between them. With none, it never inserts the container that the block
  renders into, and later updates go to a detached element with no warning.
- **Evidence.** After hydration, setting the flag leaves `beforeafter`. The same
  tree mounted gives `beforeSHOWNafter`. In review 1b's slice, the message for a
  refused command never appeared.
- **Change.** The walker already knows the parent:

```diff
-      let parent: option<Dom.element> = switch contentNodes->Array.get(0) {
-      | Some(firstNode) => RuntimeDom.getParentNode(firstNode)->Nullable.toOption
-      | None => None
-      }
@@
-      switch (parent, DOMWalker.peek(walker)) {
-      | (Some(p), Some(nextNode)) => RuntimeDom.insertBefore(p, container, nextNode)
-      | (Some(p), None) => RuntimeDom.appendChild(p, container)
-      | (None, _) => () /* No content nodes, nothing to do */
+      switch DOMWalker.peek(walker) {
+      | Some(nextNode) => RuntimeDom.insertBefore(walker.parent, container, nextNode)
+      | None => RuntimeDom.appendChild(walker.parent, container)
       }
```

- **Who else it affects.** Every hydrated app with a condition that starts empty.
  One more `<div style="display: contents">` is inserted per such block, as the
  render path does already.

### X4. Static text that is empty, or next to another, shifts hydration

- **Problem.** The browser makes no node for an empty text such as `View.null()`,
  and one node for two texts in a row. Hydration stepped over one node per text,
  so refs, handlers and signals after them landed on the wrong element.
- **Evidence.** The search field on a freshly loaded ticket list did nothing.
  [Review 4b](./fullstack-reviews/4b-xote-null-hydration.md) reproduced twelve variants, some
  without any warning.
- **Change.** `src/Hydration.res` steps over a node only when it is a text node,
  in one `case`. The test in `tests/Hydration_test.res` covers the variants.

### Observed, not proposed

| Observation | Consequence here |
|---|---|
| **X2.** An effect in a component body runs during a server render and stays subscribed, although `SSR.resi` says "effects do not run". Making it do nothing there changes the HTML of apps that compute a first value in an effect, and a module-level store first built during a render would lose its effect | Effects in rendering code go inside `View.onMount`; checked by script. Worth its own issue |
| **X3.** A hydrated keyed row whose root is a component or a condition cannot be moved or removed. Review 1c found the fix correct and would approve it separately | Rows are written `<li><TicketRow /></li>`. Worth its own issue |
| `Computed.make(~equals)` does not keep a conditional block still, although `Computed.resi` says it "keeps dependents asleep". The cause is in the scheduler of `rescript-signals` | `Page.select` is not a `Computed` |
| `SSRState.generateScript` escapes `</script>` in lower case only, so `</SCRIPT>` ends the element | Not used |
| `Router.link` and `Router.Link` take over Ctrl-click and Cmd-click. `Router.resi` says only a plain left click is intercepted | Accepted in the proof of concept |
| The PPX drops the content of an interface file, so any `.resi` in a package that uses it fails to compile with `End_of_file` (a dangling `else` in `ppx/ppx.ml`) | No `.resi` in the contexts and `app/ui`; no PPX in the kit. Worth its own issue |
| `tests/Async_test.res`, "a failure thrown outside any boundary does not stop a boundary from catching it", fails on an untouched checkout, on Node 22 and 24, and on a clean `npm ci` of `main` with the Node 24.10 that CI uses. CI never runs `tests/AsyncTests`, so nobody saw it. The bug: an `ErrorBoundary` does not catch a failed `Async` value that is also read outside any boundary | Not met: the kit's one `Async` value never rejects. Left alone, as it blocks nothing. `npm test` in the root stops there |
| `SSR.renderToStringWithRoot` adds comments only. Its documentation says it adds the wrapper `hydrateById` looks for | The document template has its own `<div id="root">` |

## Relatives

Pushing again what an open view depends on is not a new idea, and neither is
loading a screen's data as one value. What follows is from general knowledge of
these projects, not from building the same app in each.

| Relative | Shared with C | Different here | Where it is better |
|---|---|---|---|
| **Phoenix LiveView** | The server owns the truth and pushes changes to an open view | The view runs in the browser and data is pushed, not markup. The server keeps an open stream per viewer and no state of the screen, so typing and toggling need no round trip | Mature, and built for very many connections and several nodes. Subscriptions by topic, so a change wakes only who cares. Sends differences |
| **Meteor** | Open screens stay up to date by themselves; the client runs a method first and corrects it after | No collections in the browser and no queries there. The browser gets answers, not documents it can search | Only changed documents travel. Works with several servers |
| **Convex** | A screen subscribes to query functions, and never invalidates | Storage is an interface with any database behind it, and freshness is crude: everything is asked again | Tracks what each query read and runs only what is affected. That is the real solution to C's largest cost |
| **tRPC, and loaders as in Remix** | A typed contract; the data of a screen known before it renders, so no waterfalls | No client cache or refetching, commands are data and not calls, and codecs are written out | Nearly no code per operation, because types are inferred. Large communities, streaming, forms that work without a script |

What we have not seen elsewhere in this form is one pure `decide` with three jobs:
the rule on the server, whether a button is offered, and the optimistic result.
The rest of C is a known idea in a small, explicit form. The four are ready for
production, and this is not.

## Comparison

| | A. Contract and invalidation | B. Shared log | C. Standing questions |
|---|---|---|---|
| Concepts, counted alike | 14 | 14 | 14 |
| Files touched by a new command | Rule, contract, codec, topics, handler, UI. Four if commands were grouped in one variant as in C | Rule, codec, redaction, UI | Rule, codec, UI |
| Round trips for a command | 2 as written; 1 if the server answers the stale queries in the response | 1 | 1 |
| Work for others per command | Small message; refetch where relevant | Small message | Full answers for every open screen |
| Can show stale data silently | Yes, through a wrong topic, or a change made outside a command | Through an error in a fold | Yes, if a change made outside a command does not call `changed()` |
| Optimistic update | Edits cache keys; could call the rule | Free | The rule, applied to the page's data |
| Undo after refusal | Restore a snapshot | Drop pending events | Drop the assumption |
| Risk of showing too much | Topic names | Event history | The answers only |
| Back navigation | Instant | Instant | Asks again |
| Offline work | Reading only | Possible | No |
| Audit trail | If events are stored | Built in | Not included |
| Scales to many writers | Best | Good per stream, poor for lists | Worst |
| Changing it later | Easy | Hard: events are permanent | Easy |
| Familiar to newcomers | Most | Least | In between |
