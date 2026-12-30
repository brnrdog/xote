/***
What a screen's view receives: its data, kept up to date by the server, and the
way to send commands.

**Read text from `data`, and conditions from a `select`.** An `if` or `switch`
in JSX rebuilds what is inside it whenever a signal in its condition is written,
and `data` is written each time an answer changes. A half-typed form inside such
a block would be lost. A `select` is written only when its value differs.

```rescript
let assignee = page->Page.select(data => data.ticket.assignee)
<div>
  <h1> {Signal.get(page.data).ticket.subject} </h1>
  {switch Signal.get(assignee) {
  | Some(person) => <p> {person.name} </p>
  | None => <p> {"Nobody"} </p>
  }}
</div>
```
*/

/**
- `Loading`: the next screen is being fetched. This one stays until then.
- `Offline`: no connection to the server. The kit keeps trying.
- `Outdated`: a new version of the app is out. Commands are not carried out
  until the page is loaded again.
*/
type status = Connection.status = Settled | Loading | Offline | Outdated

type internal<'data>

type t<'data> = {
  /** The latest answers, with the assumptions of commands in flight applied. */
  data: Signal.t<'data>,
  /** Shown once, by the app's frame. */
  status: Signal.t<status>,
  internal: internal<'data>,
}

/** A value read out of `data`, written only when it differs. Call it in a
    component body: it ends with the component. */
let select: (t<'data>, 'data => 'value) => Signal.t<'value>

/** One button's or form's line to the server. Call it in a component body. */
let action: (t<'data>, Commands.t<'command, 'error>) => Action.t<'data, 'command, 'error>

/* What follows is for `Screen`. */

/** Half-done writes, so that several pages can be written as one. */
type write
let make: ('data, Connection.t) => t<'data>
let answered: (t<'data>, 'data) => write

/** Writes the selects of every page, then the data of every page, in one batch. */
let commit: array<write> => unit
