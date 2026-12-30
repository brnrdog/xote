/***
One button's or form's line to the server. `Page.action` makes one.
*/

/** `Refused` is the context's own answer: its rules turned the command down. */
type state<'error> = Idle | Sending | Done | Refused('error) | NotDone(Connection.problem)

type t<'data, 'command, 'error> = {
  state: Signal.t<state<'error>>,
  /**
  Sends a command. Does nothing while the previous one is on its way.

  - `assume` shows the expected result at once. It is a function of the page's
    data, applied over every answer until the command settles and then dropped,
    so a refusal needs no undoing. It can meet data that already includes the
    change, so applying it twice has to be harmless.
  - `onDone` runs when the command was carried out and the new answers are shown.
    Not if the person has left the screen by then: it could take them back.
  */
  run: ('command, ~assume: 'data => 'data=?, ~onDone: unit => unit=?) => unit,
}
