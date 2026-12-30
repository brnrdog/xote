type problem = Connection.problem =
  | Unreachable
  | Outdated
  | Denied(Denied.t)
  | Crashed(string)

type state<'error> = Idle | Sending | Done | Refused('error) | Unsent(problem)

type t<'data, 'command, 'error> = {
  state: Signal.t<state<'error>>,
  run: ('command, ~assume: 'data => 'data=?, ~onDone: unit => unit=?) => unit,
}
