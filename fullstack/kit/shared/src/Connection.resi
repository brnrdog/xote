/***
What an open page can ask of the process it runs in. `Client` makes the real
one. During a server render nothing can be sent. Internal to the kit; its types
are shown to apps by `Page` and `Action`.
*/

type status = Settled | Loading | Offline | Outdated

type problem =
  | Unreachable
  | Outdated
  | Denied(Denied.t)
  | Crashed(string)

type outcome = Done | Refused(JSON.t) | Unsent(problem)

type t = {
  status: Signal.t<status>,
  /** Never rejects. The answers are the screen's own, or `None` if they are older
      than what it shows, or if the screen has been left. */
  send: (~context: string, JSON.t) => promise<(outcome, option<Answers.t>)>,
  /** Writes answers to every page of the open screen. */
  show: Answers.t => unit,
}

let onServer: unit => t
