/***
One button's or form's line to the server. `Page.action` makes one.
*/

/**
`Sending` lasts until every command given to `run` has settled. Then it is `Done`
if all were carried out, and otherwise what the last one that failed came to.
`Refused` is the context's own answer: its rules turned the command down.
*/
type state<'error> = Idle | Sending | Done | Refused('error) | NotDone(Connection.problem)

type t<'data, 'command, 'error> = {
  state: Signal.t<state<'error>>,
  /**
  Sends a command. The commands of one action are sent one at a time, in the
  order they were given: one that comes too early waits. The same command as the
  one just before it, while that is on its way or waiting, is not sent again, so
  pressing a button twice is harmless. So let a command name the state it wants,
  "vote for this", and not a step such as "one more" or "toggle".

  A refusal does not stop the commands after it. When the server did not reply or
  could not do its work (`NotDone`), those that wait are dropped.
  So are they when the page goes: by a reload, signing out, or closing the tab.

  - `assume` shows the expected result at once. It is a function of the page's
    data, applied over every answer until the command settles and then dropped,
    so a refusal needs no undoing. It can meet data that already includes the
    change, so applying it twice has to be harmless.
  - `onDone` runs when this command was carried out and the new answers are shown.
    Not if the person has left the screen by then: it could take them back.
  */
  run: ('command, ~assume: 'data => 'data=?, ~onDone: unit => unit=?) => unit,
}
