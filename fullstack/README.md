# Xote Live: a proof of concept

Fullstack apps with [Xote](../README.md) whose screens stay up to date.

A screen is a question, and the server keeps answering it for as long as the screen is open. That is the whole model. The client has the latest answers and no cache, so it never has to decide what is stale.

Needs Node 22.13 or later.

```bash
npm install
```

```bash
npm run example desk
```

```bash
npm test
```

The second command starts one of the apps below at <http://127.0.0.1:3000>, or where `HOST` and `PORT` say, and has to run in this directory. `desk` is the support desk, which the rest of this page explains. Sign in to it as an agent, `ada@desk.test`, in one browser and as a customer, `carl@example.test`, in another; the password is `demo`. Data is kept in `data/`: delete it to start again.

`npm run test:domain` runs only what needs no server, DOM or database. The browser tests need `playwright` with Chromium.

The apps are in `examples/`, from small to large. `live/` is Xote Live itself, what they are built on. Its modules are `Live` in code that runs on both sides, and `LiveServer` on the server.

| | Shows | Start it with |
| --- | --- | --- |
| [`examples/minimal`](./examples/minimal), a guestbook | A query, a command and a screen. No sign-in, no storage | `npm run example minimal` |
| [`examples/lunch`](./examples/lunch), a poll | Names and passwords, SQLite, and votes that show at once. One context. Sign in as Ada, Ben or Cleo, password `demo` | `npm run example lunch` |
| [`examples/chat`](./examples/chat), rooms with messages | Real time, a long list that grows, and joining with a name alone, which proves nothing about who it is | `npm run example chat` |
| [`examples/desk`](./examples/desk), a support desk | Two contexts, roles, filters, forms with shared validation | `npm run example desk` |

`npm run dev desk`, or another name, is for working on one: it compiles, bundles and restarts the server after every change. An open page reloads when its script or style has changed, and what was typed in it is lost. After a deploy it does not: it says that a new version is out, and leaves the reload to the person. Stop it before `npm test` or `npm run example`, since only one build can watch or write at a time, and start it again after adding a package. What an app keeps in memory, like the guestbook's entries, is lost at each restart.

## Start your own app

```bash
npm run new todo-list
```

```bash
npm run dev todo-list
```

The first makes `examples/todo-list`, an app that runs: the guestbook, with your name in place of its own. `npm run new todo-list lunch` starts from the poll instead, if people sign in or something is stored. It copies the files, adds the two packages to [`rescript.json`](./rescript.json) and runs `npm install`. That is all it does: the files are ordinary ones, to read, change and commit. [`scripts/new.mjs`](./scripts/new.mjs) is short.

To remove an app, delete its directory and its two lines in `rescript.json`, and run `npm install`. The build and `npm run check` name whatever does not fit together.

This is the guestbook's server:

```rescript
let context = () => {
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
  contexts: [context()], /* what the app answers and does */
})
```

For sign-in, give `Session.make` in place of `Session.none`, as [`People.res`](./examples/lunch/server/src/People.res) of the poll does. When a context has its own word for a user, `context->Server.actingAs(user => …)` translates.

[`App.res`](./examples/minimal/shared/src/App.res) of the guestbook is a whole screen: `Live.Screen.make(~title, ~needs, ~view)`, where `needs` are the questions the server answers, and a `Live.Form` that sends a command with `page->Live.Page.action(Api.commands)`. No code of an app loads, caches or refreshes anything.

### What `Server.start` does for you

All of it is in `live/server/src`, reached by go-to-definition from `Server.start`.

| It | Where | To change it |
| --- | --- | --- |
| Listens on `HOST` and `PORT` | `Server.start`, `NodeHttp` | `Server.make` is the same server as a function |
| Writes the HTML document | `Document` | `head` and `lang` |
| Sends strict security headers: nothing from other sites, no inline script | `Server.headers` | |
| Serves the built files under `/assets/`, cached by their hash | `Assets` | |
| Denies a visitor who is not signed in, before your function runs | `Server.answer`, `Server.commands` | `Server.publicAnswer` |
| Refuses forms and commands from other sites, by comparing `Origin` with `Host`: a proxy has to pass `Host` on | `Server.runRoute`, `runCommand` | |
| Answers open screens again after a command or a form that gave `Ok` | `Streams.raise` | |
| Keeps the session: a cookie for seven days, sent over TLS only, except on `localhost` | `Session` | Write a `Session.t` yourself |
| Logs faults to stderr, and shows only a reference | `Server.make`, `fault` | `log` |

## Layout

| Where | What |
| --- | --- |
| `live/` | The reusable parts, `Live` and `LiveServer`. They know nothing about any app. See [its README](./live/README.md) |
| `examples/<name>/shared` | `App.res`: which address shows which screen. `Main.res`: the browser's `main`. In a small app the rules, queries, commands and screens too |
| `examples/<name>/server` | `Main.res`: the server's `main`. In a small app the storage and the answers too |
| `examples/desk/contexts/<name>/shared` | The rules, queries, commands and screens of a *bounded context*: a part of the business with its own words, here Ticketing and Accounts |
| `examples/desk/contexts/<name>/server` | Its storage, and its answers |

With contexts, two more files put the app together: `Wiring.res` in `desk/server` says which contexts there are and how they meet, and `Shell.res` in `desk/shared` is what surrounds every screen.

Each directory is a package, and the compiler refuses what is not among its dependencies: a context cannot name another context, nor browser code server code. `scripts/check-boundaries.mjs` refuses what the compiler lets through, such as a clock in a rule.

## The concepts

| | |
| --- | --- |
| **Domain module** | `Ticket.res`. Types and pure functions. `Ticket.decide(current, command, facts)` holds every rule about changing a ticket and returns the new ticket or an error |
| **Facts** | What a rule needs to know besides the thing itself: who, when, and who the agents are. Passed in, never looked up |
| **Codec** | How a value travels as JSON. `Codec.object` and `Codec.variant` describe a record or a variant once, for both directions |
| **Query** | A name and two codecs: what it takes and what it answers. In the context's `Api.res` |
| **Commands** | One value per context: a name, and the codecs of its command and error variants |
| **Needs** | A screen's questions as a plain value: `Needs.both(Needs.ask(Api.ticket, id), Needs.ask(Api.people, ()))`. All are answered at once |
| **Screen** | A title, needs, and a view that is called only with data |
| **Page** | What a view receives. Read text from `page.data`, and conditions from `page->Page.select(…)` |
| **Action** | One button's or form's line to the server: `state`, and `run(command, ~assume, ~onDone)`. It sends one command at a time, in order |
| **Form** | `Live.Form`, with `Form.Field`, `Form.Choice` and `Form.Button`. What is typed or chosen is in signals of your own. They keep what was entered before the script ran, and hold buttons back until then |
| **Context** | On the server, one value: `Server.context(~answers, ~commands, ~routes)`. The functions of answers and commands get the actor, who is signed in |
| **Route** | `Server.publicPost(path, …)`: an HTML form that is answered with a page. Anybody can send it. For signing in and out, or a contact form |
| **Session** | Who is asking. `Session.make` takes a store, how to find a user, and that user's rights as text |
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

Nothing was written for other people's screens, or for undoing.

### The trace

Click "Assign to me" on `/tickets/t1`. Paths that start with `contexts/` or `server/` are in `examples/desk`. "→" is go-to-definition, "search" is a text search for the string shown.

| | What happens | Where | How to get to the next step |
| --- | --- | --- | --- |
| 1 | `onClick` calls `assign`, which calls `action.run({ticketId, action: Assign(…)}, ~assume)` | `TicketDetail.res`, `Assign.make` | → `Live.Page.action` |
| 2 | Encodes the command, applies the assumption, and calls `connection.send(~context)` | `live/shared/src/Page.res`, `action` | The comment there names `Client.connection` |
| 3 | `POST /_command`, with the stamp and the questions of this screen | `live/shared/src/Client.res`, `connection` | → `Wire.command`, then its references |
| 4 | Checks origin, stamp and size, denies visitors, and finds the context by its name | `live/server/src/Server.res`, `runCommand` | search `"ticketing"` |
| 5 | That is the `context` of `Api.commands` | `contexts/ticketing/shared/src/Api.res` | references of `commands` |
| 6 | The function gets the actor and the facts | `contexts/ticketing/server/src/Service.res`, `make` | → `store.update`, `Ticket.decide` |
| 7 | In one transaction: read the ticket, decide, write it | `TicketStore.res`, `sqlite`. Chosen in `server/src/Main.res` | → `Ticket.decide` |
| 8 | The rule says yes | `Ticket.res`, `decide` | back to step 4 |
| 9 | `Streams.raise` wakes every open stream. The sender's questions are answered again, in the reply | `Server.res`, `runCommand`, `answerAll` | → `Wire.reply` |
| 10 | Drops the assumption, and writes the answers in one batch | `Page.res`, `action`, then `Client.res`, `show`, and `Page.commit` | → `Page.t` |
| 11 | `page.data` has changed, so the name is written | `TicketDetail.res`, `Content.make`, `id="assignee"` | |

Everybody else's screen: `Streams.raise` → `Streams.stream` → `streamAnswers` in `Server.res` answers that screen's questions, for that person → `answers` in `Client.listen` → step 10.

A page load is `showPage` in `Server.res`: find the screen in `App.res`, answer its questions, render, and embed the answers. `Client.start` then makes the same screen from the same answers and takes over the page's elements.

## What Xote Live does that you would not see

- **Navigation.** The old screen stays until the new one's answers are there, with `page.status` as `Loading`.
- **Focus.** A new screen gets the focus, on its outermost element.
- **Streams.** Each visible tab has one, `GET /_live`. A hidden tab closes its own. A broken stream is opened again; until then `page.status` is `Offline`.
- **Reloads.** Each page carries a stamp: the version of the app, and who is signed in. When the person changes, it reloads. After a deploy it says so and waits: typed text stays, commands are refused, and the next link loads the new version.
- **Sending.** What `run` is given while a command is on its way shows at once and is sent after it. The same command twice in a row is sent once. A refusal does not stop those that wait. When the server does not reply, fails or has a new version, they are dropped and the person is told. When the page goes they are dropped too, and nobody is told.

## How to add…

**A command.** Add a case to `action` in the domain module. The compiler then asks for it in `decide`, and for its name in the codec. It does **not** ask for it in the codec's list of cases: add it there, and a value to the round-trip test. If you forget, sending it fails with its name. Then call it from a component with `Page.action`. The server needs nothing.

**A query.** Declare it in the context's `Api.res`, answer it in the context's `Service.res`, and ask it with `Needs.ask`. Without the answer the screen fails and the log names the query. `examples/desk/server_test.mjs` opens every screen: add the address of a new one there.

**A field of something stored.** Add it to the type and follow the compiler through the rules, the codec, the stores and the tests. Then what it does not see:

- **Storage.** A step at the **end** of `migrations`, with a default for the rows that exist; never edit an old step. The column in both halves of the `INSERT`, and under `DO UPDATE SET` if it can change. In the store's test, a value that is not the default, and another in `changed`.
- **A variant without contents.** Its codec is `Codec.named` with a list of the cases. Give each to the round-trip test, which finds one missing from the list.
- **A filter by it.** `Ticket.filter` and `matches`, the `WHERE` in `TicketStore`, both functions of `TicketUrl`, and in `TicketList` the links and what the search form keeps.
- **The `.mjs` tests** write commands as JSON: run them.

**Something only some may see.** A codec does not know who is asking, so what they may not see has to be out of the answer before. Best have two types, one as stored and one for the query to answer with, without that field. Then a forgotten filter does not compile; with one type nothing notices. Mind what gives it away too, such as the time of the last change.

**A form.** A signal per field, a `Live.Form` whose `onSubmit` calls `action.run`, and a `Live.Outcome` for what went wrong. `App.res` of the guestbook is the shortest, `NewTicket.res` of the desk has a message at each field. Give `state` to the fields and they cannot be changed while the command is on its way, so that `onDone` can empty them. Signing in is a plain `<form method="post">`, since it has to work without a script.

**A screen.** A module with `let screen = Live.Screen.make(…)`, named under `public` in the context's `rescript.json`, and a line in `App.res`.

**A context.** Two packages in `contexts/` of the app, named in the root `rescript.json`. The modules with its rules go under `domain` in its `package.json`. Its server module returns a `Server.context`, which goes under `contexts` in `Wiring.res`.

## Limits

- **Every successful command answers every open screen again.** That suits an internal tool, not a public site with many writers. Answers are sent whole: in the chat, one message to 200 people is 1.5 MB, in 43 ms on one machine. Sending only what changed is what would fix that.
- **One process.** Revisions and streams are in memory.
- A change made outside a command or a form is shown to nobody until the next one. That includes a new day.
- A lock on the database, or hashing a password, stops the whole process while it lasts.
- Nothing limits streams per person, or how often a password is guessed. An open page notices late that its session has expired.
- **A reload, signing out or closing the tab loses commands that wait** for the one before them, although the page has shown them as done. The one on its way arrives or not, as with any page.
- Over plain `http`, signing in works on `localhost` only: a browser drops the `Secure` cookie.
- **While there is no agent, example accounts** with the password `demo` are added at every start. Take `Seed.fill` out of the desk's `Main.res` before anybody else can reach the server, and `Demo.fill` out of the poll's.
- A webhook, a download or a health check needs a function of your own around `Server.make(config)`, given to `NodeHttp.serve`.
- Any host name is accepted. On a private network and without sign-in, another site could use that (DNS rebinding).
- A failed promise that nobody waits for ends the process.
- The bundle check proves which *modules* are in the bundle. It does not find a secret that somebody writes into shared code.
- Before the script runs, only links, searching, and signing in and out work. Every button that sends a command is disabled until then.
- The focus is lost when somebody else's change removes or rebuilds what has it. Going back restores the scroll position too early. Ctrl-click on a link opens no new tab. In the chat, going to another room or showing older messages drops a half-typed one.

The design, the alternatives and what each costs are in [`docs/proposals/fullstack.md`](../docs/proposals/fullstack.md).
