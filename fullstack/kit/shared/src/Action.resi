/***
One button's or form's line to the server. `Page.action` makes one.
*/

/** Why nobody can say that a command was carried out or turned down. */
type problem = Connection.problem =
  | /** No response. It may have been carried out. */ Unreachable
  | /** The app or the person signed in has changed. Not carried out. */ Outdated
  | /** This viewer may not send it. Not carried out. */ Denied(Denied.t)
  | /** A fault. The server's log has the details under this reference. */ Crashed(string)

/** `Refused` is the context's own answer: its rules turned the command down. */
type state<'error> = Idle | Sending | Done | Refused('error) | Unsent(problem)

type t<'data, 'command, 'error> = {
  state: Signal.t<state<'error>>,
  /**
  Sends a command. Does nothing while the previous one is on its way.

  - `assume` shows the expected result at once. It is a function of the page's
    data, applied over every answer until the command settles and then dropped,
    so a refusal needs no undoing. It can meet data that already includes the
    change, so applying it twice has to be harmless.
  - `onDone` runs when the command was carried out and the new answers are shown.
  */
  run: ('command, ~assume: 'data => 'data=?, ~onDone: unit => unit=?) => unit,
}
