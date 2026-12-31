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

`npm start` serves <http://127.0.0.1:3000>, or what `HOST` and `PORT` say. Sign in as an agent, `ada@desk.test`, in one browser and as a customer, `carl@example.test`, in another; the password is `demo`. Data is kept in `data/`: delete it to start again.

`npm run test:domain` runs only what needs no server, DOM or database. The browser tests need `playwright` with Chromium.

## Start your own app

Copy [`examples/minimal`](./examples/minimal), a guestbook. `npm run example` starts it. This is its server:

```rescript
let guestbook = () => {
  let entries = ref([])
  Server.context(
    ~answers=[Server.answer(Api.entries, async (_, ()) => Ok(entries.contents))],
    ~commands=Server.commands(Api.commands, async (_, entry) =>
      Guestbook.sign(entry)->Result.map(entry => entries := [...entries.contents, entry])
    ),
  )
}

Server.start({
  app: App.app, /* which address shows which screen; shared with the browser */
  assets: "examples/minimal/shared/dist", /* what Vite built */
  session: Session.none, /* who is asking */
  contexts: [guestbook()], /* what the app answers and does */
})
```

For sign-in, give `Session.make` in place of `Session.none`, as `contexts/accounts/server` does. When a context has its own word for a user, `context->Server.actingAs(user => …)` translates.

### What `Server.start` does for you

All of it is in `kit/server/src`, reached by go-to-definition from `Server.start`.

| It | Where | To change it |
| --- | --- | --- |
| Listens on `HOST` and `PORT` | `Server.start`, `NodeHttp` | `Server.make` is the same server as a function |
| Writes the HTML document, with strict security headers | `Document`, `Server.headers` | `head` and `lang` |
| Serves the built files under `/assets/`, cached by their hash | `Assets` | |
| Denies a visitor who is not signed in, before your function runs | `Server.answer`, `Server.commands` | `Server.publicAnswer` |
| Refuses forms and commands from other sites | `Server.runRoute`, `runCommand` | |
| Answers open screens again after a command or a form that gave `Ok` | `Live.raise` | |
| Keeps the session: a cookie for seven days, sent over TLS only, except on `localhost` | `Session` | Write a `Session.t` yourself |
| Logs faults to stderr, and shows only a reference | `Server.make`, `fault` | `log` |

## What a screen looks like

A trimmed `NewTicket.res`:

```rescript
module Form = {
  @xote.component
  let make = (~page: Kit.Page.t<Ticket.people>) => {
    let action = page->Kit.Page.action(Api.commands)
    …
    let submit = event => {
      TicketForm.preventDefault(event)
      action.run({ticketId, action: OpenNew(draft())})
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
  ~needs=Kit.Needs.ask(Api.people, ()), /* the server answers this */
  ~view=page => <main> <h1> {"New ticket"} </h1> <Form page /> </main>,
)
```

No code of the app loads, caches or refreshes anything.

## Layout

| Where | What |
| --- | --- |
| `contexts/<name>/shared` | A *bounded context* is a part of the business with its own words: here Ticketing, and Accounts. Its rules, queries, commands and screens, for both sides |
| `contexts/<name>/server` | Its storage, and its answers |
| `app/ui` | `App.res`: which address shows which screen. `Shell.res`: what surrounds it. `Main.res`: the browser's `main` |
| `app/server` | `Main.res`: the server's `main`, with real storage. `Wiring.res`: which contexts, and how they meet |
| `examples/minimal` | The smallest app |
| `kit/` | The reusable parts, `Kit` and `KitServer`. They know nothing about this app. See [its README](./kit/README.md) |
| `scripts/check-boundaries.mjs` | What may refer to what, and what may be in the bundle |

Each directory is a package, so the compiler refuses what is not among its dependencies: a context cannot name another context, and browser code cannot name server code. The check script refuses what the compiler lets through, such as a clock in a domain module.

## The concepts

| | |
| --- | --- |
| **Domain module** | `Ticket.res`. Types and pure functions. `Ticket.decide(current, command, facts)` holds every rule about changing a ticket and returns the new ticket or an error |
| **Facts** | What a rule needs to know besides the thing itself: who, when, and who the agents are. Passed in, never looked up |
| **Codec** | How a value travels as JSON: `encode` and `decode`. What `encode` leaves out never reaches a browser |
| **Query** | A name and two codecs: what it takes and what it answers. In the context's `Api.res` |
| **Commands** | One value per context: a name, and the codecs of its command and error variants |
| **Needs** | A screen's questions as a plain value: `Needs.both(Needs.ask(Api.ticket, id), Needs.ask(Api.people, ()))`. All are answered at once |
| **Screen** | A title, needs, and a view that is called only with data |
| **Page** | What a view receives. Read text from `page.data`, and conditions from `page->Page.select(…)` |
| **Action** | One button's or form's line to the server: `state`, and `run(command, ~assume, ~onDone)` |
| **Context** | On the server, one value: `Server.context(~answers, ~commands, ~routes)`. Each function gets the actor, who is signed in |
| **Route** | `Server.post(path, …)`: an HTML form that is answered with a page. Only signing in and out need one |
| **Session** | Who is asking. `Session.make` takes a store, how to find a user, and the text that identifies one |
| **Store** | A record of functions a context needs from storage. There are two: in memory, and SQLite |

There are three kinds of "no", each in one place:

- the context's own error, such as `TicketClosed`: next to the button, in the words of `TicketText.error`;
- `Denied`, such as `NotFound`: the app's `denied` screen, with that status code;
- a fault: one line with a reference, which is also in the server's log.

## One feature, end to end

"Assign a ticket" is four pieces of code.

1. **The rule**, in `Ticket.decide`: the case `(Some(ticket), Assign({agentId}))`.
2. **How it travels**: the `assign` cases of `TicketCodec.action`.
3. **The button**: `TicketDetail.Assign`. It asks `decide` whether to show itself. It passes `decide` as `~assume`, so the expected result shows at once. If the server refuses, it is dropped and the reason appears.
4. **The storage**: the `assignee_id` column, in `TicketStore.sqlite`.

Nothing was written for the server, for other people's screens, or for undoing.

### The trace

Click "Assign to me" on `/tickets/t1`. "→" is go-to-definition, "search" is a text search for the string shown.

| | What happens | Where | How to get to the next step |
| --- | --- | --- | --- |
| 1 | `onClick` calls `assign`, which calls `action.run({ticketId, action: Assign(…)}, ~assume)` | `TicketDetail.res`, `Assign.make` | → `Kit.Page.action` |
| 2 | Encodes the command, applies the assumption, and calls `connection.send(~context)` | `kit/shared/src/Page.res`, `action` | The comment there names `Client.connection` |
| 3 | `POST /_command`, with the stamp and the questions of this screen | `kit/shared/src/Client.res`, `connection` | → `Wire.command`, then its references |
| 4 | Checks origin, stamp and size, denies visitors, and finds the context by its name | `kit/server/src/Server.res`, `runCommand` | search `"ticketing"` |
| 5 | That is the `context` of `Api.commands` | `contexts/ticketing/shared/src/Api.res` | references of `commands` |
| 6 | The function gets the actor and the facts | `contexts/ticketing/server/src/Service.res`, `make` | → `store.update`, `Ticket.decide` |
| 7 | In one transaction: read the ticket, decide, write it | `TicketStore.res`, `sqlite`. Chosen in `app/server/src/Main.res` | → `Ticket.decide` |
| 8 | The rule says yes | `Ticket.res`, `decide` | back to step 4 |
| 9 | `Live.raise` wakes every open stream. The sender's questions are answered again, in the reply | `Server.res`, `runCommand`, `answerAll` | → `Wire.reply` |
| 10 | Drops the assumption, and writes the answers in one batch | `Page.res`, `action`, then `Client.res`, `show`, and `Page.commit` | → `Page.t` |
| 11 | `page.data` has changed, so the name is written | `TicketDetail.res`, `Content.make`, `id="assignee"` | |

Everybody else's screen: `Live.raise` → `Live.stream` → `streamAnswers` in `Server.res` answers that screen's questions, for that person → `answers` in `Client.listen` → step 10.

A page load is `showPage` in `Server.res`: find the screen in `App.res`, answer its questions, render, and embed the answers. `Client.start` then makes the same screen from the same answers and takes over the page's elements.

## What the kit does that you would not see

- **Navigation.** The old screen stays until the new one's answers are there, with `page.status` as `Loading`. The open screen is one `Async` value over the location.
- **Focus.** A new screen gets the focus, on its outermost element.
- **Streams.** Each visible tab has one, `GET /_live`. A hidden tab closes its own. A broken stream is opened again; until then `page.status` is `Offline`.
- **Reloads.** Each page carries a stamp: the version of the app and who is signed in. When that person changes, the page reloads. After a deploy it says so and waits: typed text stays, the server refuses what is sent, and the next link loads the new version.
- **Sending.** `run` does nothing while the previous command is on its way. Nothing is sent twice: if no reply comes, the person is told that the change may have been made. `onDone` is not called once they have left the screen.

## How to add…

**A command.** Add a case to `action` in the domain module. The compiler then asks for it in `decide` and `encode`. It does **not** ask for it in `decode`: add it there, and a value to the round-trip test. Then call it from a component with `Page.action`. The server needs nothing.

**A query.** Declare it in the context's `Api.res`, answer it in the context's `Service.res`, and ask it with `Needs.ask`. If you forget the answer, the screen fails and the log names the query. `server_test.mjs` opens every screen to find that out: add the address of a new one there.

**A field of something stored.** Add it to the type and follow the compiler through the rules, both halves of the codec, the stores and the tests. Then what it does not see:

- **Storage.** A step at the **end** of `migrations`, with a default for the rows that exist; never edit an old step. The column in both halves of the `INSERT`, and under `DO UPDATE SET` if it can change. In the store's test, a value that is not the default, and another in `changed`.
- **A variant without contents.** Its codec is `Codec.named` with a list of the cases. Give each to the round-trip test, which finds one missing from the list.
- **A filter by it.** `Ticket.filter` and `matches`, the `WHERE` in `TicketStore`, both functions of `TicketUrl`, and in `TicketList` the links and what the search form keeps.
- **The `.mjs` tests** write commands as JSON: run them.

**A screen.** A module with `let screen = Kit.Screen.make(…)`, named under `public` in the context's `rescript.json`, and a line in `App.res`.

**A context.** Two packages beside the others, named in the root `rescript.json`. Its server module returns a `Server.context`, which goes under `contexts` in `Wiring.res`.

## Limits

- **Every successful command answers every open screen again.** That suits an internal tool, not a public site with many writers.
- **One process.** Revisions and streams are in memory.
- A change made outside a command or a form is shown to nobody until the next one.
- A lock on the database, or hashing a password, stops the whole process while it lasts.
- Nothing limits how many streams somebody opens, or how often they guess a password.
- An open page notices late that its session has expired.
- Over plain `http`, signing in works on `localhost` only: a browser drops the `Secure` cookie.
- Paths such as `data/` are looked up from where the server is started.
- **An empty database is always filled with four accounts** with the password `demo`. Take `Seed.fill` out of `Main.res` before anybody else can reach the server.
- The check for other sites compares the host, not `http` with `https`, since a proxy may end TLS.
- The bundle check proves which *modules* are in the bundle. It does not find a secret that somebody writes into shared code.
- Before the script runs, only links, searching, and signing in and out work. Every button that sends a command is disabled until then.
- The focus is lost when somebody else's change removes the button, or rebuilds the row, that has it. Going back restores the scroll position too early. Ctrl-click on a link opens no new tab.

The design, the alternatives and what each costs are in [`docs/proposals/fullstack.md`](../docs/proposals/fullstack.md).
