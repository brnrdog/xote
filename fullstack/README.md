# Support desk: a fullstack proof of concept for Xote

A screen is a question, and the server keeps answering it for as long as the screen is open. That is the whole model. The client has the latest answers and no cache, so it never has to decide what is stale.

Needs Node 22.13 or later.

```bash
npm install
```

```bash
npm start
```

```bash
npm test
```

`npm start` prints its address and the demo accounts (password `demo`). Sign in as an agent in one browser and as a customer in another. Data is kept in `data/desk.sqlite`; delete the directory to start again. `PORT`, `HOST`, `DATABASE` and `ASSETS` change the obvious things. Set `SECURE_COOKIES=1` as soon as the site is served over TLS.

`npm run test:domain` runs only what needs no server, DOM or database. The browser tests need `playwright` with Chromium, and say so loudly when they are skipped.

## What a screen looks like

A trimmed `NewTicket.res`, with the query it needs. This is the client's and the contract's side, without the codecs:

```rescript
/* Api.res: a query has a name, and says how both its ends travel. */
let people: Kit.Query.t<unit, Ticket.people> = {
  name: "ticketing.people",
  input: Kit.Codec.unit,
  output: TicketCodec.people, /* {me: actor, agents: array<person>} */
}

/* NewTicket.res */
module Form = {
  @xote.component
  let make = (~page: Kit.Page.t<Ticket.people>) => {
    let action = page->Kit.Page.action(Api.commands)
    …
    let submit = event => {
      TicketForm.preventDefault(event)
      action.run({ticketId, action: OpenNew(draft())}, ~onDone=() =>
        Router.push(TicketUrl.ticket(ticketId), ())
      )
    }
    <form onSubmit=submit>
      <TicketForm.Field name="subject" label="Subject" text=subject … />
      <TicketForm.Button label="Open ticket" state=action.state />
      <Kit.Outcome state=action.state refused=TicketText.error />
    </form>
  }
}
let screen = Kit.Screen.make(
  ~title=_ => "New ticket",
  ~needs=Kit.Needs.ask(Api.people, ()),
  ~view=page => <main> <h1> {"New ticket"} </h1> <Form page /> </main>,
)
```

On the server, `Service.res` answers `Api.people` with a function of who is asking. No code of the app loads, caches or refreshes anything.

## Layout

| Where | What |
| --- | --- |
| `contexts/<name>/shared` | A *bounded context* is a part of the business with its own words and rules: here Ticketing, and Accounts. Rules, queries, commands and screens of a context. Runs on both sides |
| `contexts/<name>/server` | Its storage, and its answers |
| `app/ui` | `App.res`: which address shows which screen. `Shell.res`: what surrounds it. `Main.res`: the browser's `main` |
| `app/server` | `Main.res`: the server's `main`. `Wiring.res`: every connection between the parts |
| `kit/` | The reusable parts, `Kit` and `KitServer`. They know nothing about this app. See [its README](./kit/README.md) |
| `scripts/check-boundaries.mjs` | What may refer to what, and what may be in the bundle |

Each directory is a package, so the compiler refuses what is not among its dependencies: a context cannot name another context, and browser code cannot name server code. The check script refuses what the compiler lets through, such as modules that are not `public`, or a clock in a domain module.

## The concepts

| | |
| --- | --- |
| **Domain module** | `Ticket.res`. Types and pure functions. `Ticket.decide(current, command, facts)` holds every rule about changing a ticket and returns the new ticket or an error |
| **Facts** | What a rule needs to know besides the thing itself: who, when, and who the agents are. Passed in, never looked up |
| **Codec** | How a value travels as JSON: `encode` and `decode`. What `encode` leaves out never reaches a browser |
| **Query** | A name and two codecs: what it takes and what it answers. In the context's `Api.res` |
| **Commands** | One value per context: a name, and the codecs of its command and error variants |
| **Needs** | A screen's questions as a plain value: `Needs.both(Needs.ask(Api.ticket, id), Needs.ask(Api.people, ()))`. Known before anything is rendered, so all are answered at once |
| **Screen** | A title, needs, and a view that is called only with data |
| **Page** | What a view receives. Read text from `page.data`, and conditions from `page->Page.select(…)` |
| **Action** | One button's or form's line to the server: `state`, and `run(command, ~assume, ~onDone)` |
| **Answer, handler** | The server's side of a query, and of a context's commands |
| **Store** | A record of functions a context needs from storage. There are two: in memory, and SQLite |

There are three kinds of "no", each in one place:

- the context's own error, such as `TicketClosed`: next to the button, in the words of `TicketText.error`;
- `Denied`, such as `NotFound`: the app's `denied` screen, with that status code;
- a fault: one line with a reference, which is also in the server's log.

## One feature, end to end

"Assign a ticket" is four pieces of code.

1. **The rule**, in `Ticket.decide`: the case `(Some(ticket), Assign({agentId}))`.
2. **How it travels**: the `assign` cases of `TicketCodec.action`.
3. **The button**: `TicketDetail.Assign`. It asks `decide` whether to show itself. It passes `decide` as `~assume`, so the screen shows the expected result at once. If the server refuses, the assumption is dropped and the reason appears.
4. **The storage**: the `assignee_id` column, in `TicketStore.sqlite`.

Nothing was written for the server, for other people's screens, or for undoing.

### The trace

Click "Assign to me" on `/tickets/t1`. "→" is go-to-definition, "search" is a text search for the string shown.

| | What happens | Where | How to get to the next step |
| --- | --- | --- | --- |
| 1 | `onClick` calls `assign`, which calls `action.run({ticketId, action: Assign(…)}, ~assume)` | `TicketDetail.res`, `Assign.make` | → `Kit.Page.action` |
| 2 | Encodes the command, applies the assumption, and calls `connection.send(~context)` | `kit/shared/src/Page.res`, `action` | The comment there names `Client.connection` |
| 3 | `POST /_command`, with the stamp and the questions of this screen | `kit/shared/src/Client.res`, `connection` | → `Wire.command`, then its references |
| 4 | Checks origin, stamp and size, and finds the handler by the name of its context | `kit/server/src/Server.res`, `runCommand` | search `"ticketing"` |
| 5 | That is the `context` of `Api.commands` | `contexts/ticketing/shared/src/Api.res` | references of `commands` |
| 6 | The handler gets the actor and the facts | `contexts/ticketing/server/src/Service.res`, `make` | → `store.update`, `Ticket.decide` |
| 7 | In one transaction: read the ticket, decide, write it | `TicketStore.res`, `sqlite`. Chosen in `app/server/src/Main.res` | → `Ticket.decide` |
| 8 | The rule says yes | `Ticket.res`, `decide` | back to step 4 |
| 9 | `Live.raise` wakes every open stream. The sender's questions are answered again, in the reply | `Server.res`, `runCommand`, `answerAll` | → `Wire.reply` |
| 10 | Drops the assumption, and writes the answers in one batch | `Page.res`, `action`, then `Client.res`, `show`, and `Page.commit` | → `Page.t` |
| 11 | `page.data` has changed, so the name is written | `TicketDetail.res`, `Content.make`, `id="assignee"` | |

Everybody else's screen: `Live.raise` → `Live.stream` → `streamAnswers` in `Server.res` answers that screen's questions, for that person → `answers` in `Client.listen` → step 10.

A page load is `showPage` in `Server.res`: find the screen in `App.res`, answer its questions, render, and embed the answers. `Client.start` then makes the same screen from the same answers and takes over the page's elements.

## What the kit does that you would not see

- **Navigation.** The old screen stays until the new one's answers are there. Meanwhile `page.status` is `Loading`. The open screen is one `Async` value over the location.
- **Focus.** A new screen gets the focus, on its outermost element. A change of the hash alone is not a new screen.
- **Streams.** Each visible tab has one, `GET /_live`. A hidden tab closes its own. The browser opens a broken stream again by itself, and the kit does so after two seconds if the browser has given up. `page.status` is `Offline` until it answers.
- **Rows.** Parts of an answer that did not change keep their identity, so their rows keep their elements and their focus.
- **Reloads.** Each page carries a stamp: the version of the app and who is signed in. If somebody else signs in, or nobody is, the page reloads by itself. After a deploy it says so and waits: typed text stays, the server refuses what is sent, and the next link loads the new version.
- **Sending.** `run` does nothing while the previous command is on its way. Nothing is sent twice: if no reply comes, the person is told that the change may have been made. `onDone` is not called once they have left for another screen, so it cannot take them back.

## How to add…

**A command.** Add a case to `action` in the domain module. The compiler then refuses `decide` and `encode` in the codec until they have it. Add the case to `decode` too, which the compiler does **not** ask for, and a value to the round-trip test, which finds it missing. Then call it from a component with `Page.action`. The server needs nothing.

**A query.** Declare it in the context's `Api.res`, answer it in the context's `Service.res`, and ask it with `Needs.ask`. If you forget the answer, the screen fails and the log names the query and the file. `server_test.mjs` opens every screen to find that out: add the address of a new one there.

**A field of something stored.** Add it to the type and follow the compiler: rules, both halves of the codec, stores, tests. What a browser may not have does not go on this type: give it a type of its own on the server, as `AccountsStore` does with the password hash. If the field is a variant whose cases all have no contents, its codec is `Codec.named` with a list of the cases. The compiler does not notice a case missing from that list, so give each one to the round-trip test. Add a step to the **end** of `migrations`, with a default for the rows that exist, and never edit an old step. The columns are named in `summaryOfRow` and in both halves of the `INSERT`; the compiler sees neither. If the field can change, it also goes under `DO UPDATE SET`. The store's contract test runs on both stores, so give the field a value there that is not the default, and another one in `changed`. To filter by it, add it to `Ticket.filter`, `Ticket.matches`, `TicketUrl` and the `WHERE` of `list`. The `.mjs` tests write commands and filters as plain JSON, so only running them shows what they miss.

**A screen.** A module with `let screen = Kit.Screen.make(…)`, named under `public` in the context's `rescript.json`, and a line in `App.res`.

**A context.** Two packages beside the others, and its lines in `Wiring.res`.

## Limits

- **Every successful command answers every open screen again.** That suits an internal tool, not a public site with many writers.
- **One process.** Revisions and streams are in memory.
- A change made outside a command or a route is shown to nobody until the next one.
- A file lock on the database stops the whole process while it lasts, and so does hashing a password.
- Nothing limits how many streams somebody opens, or how often they guess a password.
- An open page notices late that its session has expired.
- **An empty database is always filled with four accounts** with the password `demo`, two of them agents, also with `HOST=0.0.0.0`. Take `Seed.fill` out of `Main.res` before anybody else can reach the server.
- The check that a request comes from this site compares the host and not `http` with `https`, since a proxy may end TLS.
- The bundle check proves which *modules* are in the bundle, and looks for some words only the server has. It does not find a secret that somebody writes into shared code.
- The list has no pages: it shows all that match.
- Before the script runs, only links, searching, and signing in and out work. Every button that sends a command is disabled until then.
- Going back restores the scroll position too early.
- If somebody else's change removes the button you have focused, the focus is lost. So it is if a change rebuilds the list row that you have focused.
- Ctrl-click on a link opens no new tab. That is Xote's `Router`.

The design, the alternatives and what each costs are in [`docs/proposals/fullstack.md`](../docs/proposals/fullstack.md).
