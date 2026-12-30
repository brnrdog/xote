type status = Settled | Loading | Offline | Outdated

type problem =
  | Unreachable
  | Outdated
  | Denied(Denied.t)
  | Crashed(string)

type outcome = Done | Refused(JSON.t) | Unsent(problem)

type t = {
  status: Signal.t<status>,
  send: (~context: string, JSON.t) => promise<(outcome, unit => bool)>,
}

let onServer = (): t => {
  status: Signal.make(Settled),
  send: (~context as _, _) => Promise.make((_, _) => ()),
}
