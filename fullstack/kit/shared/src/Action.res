type state<'error> = Idle | Sending | Done | Refused('error) | Unsent(Connection.problem)

type t<'data, 'command, 'error> = {
  state: Signal.t<state<'error>>,
  run: ('command, ~assume: 'data => 'data=?, ~onDone: unit => unit=?) => unit,
}
