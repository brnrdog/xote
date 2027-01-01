/***
What an open page can ask of the process it runs in. `Client.connection` makes
the real one. During a server render nothing can be sent. An app meets its types
through `Page` and `Action`.
*/

/**
- `Loading`: the next screen is being fetched. This one stays until then.
- `Offline`: no connection to the server. Xote Live keeps trying.
- `Outdated`: a new version of the app is out. Commands are not carried out
  until the page is loaded again.
*/
type status = Settled | Loading | Offline | Outdated

/** Why nobody can say that a command was carried out or turned down. */
type problem =
  /** No response. It may have been carried out. */
  | Unreachable
  /** The app or the person signed in has changed. Not carried out. */
  | Outdated
  /** This viewer may not send it, or there was a fault. Not carried out. */
  | Denied(Denied.t)

type outcome = Done | Refused(JSON.t) | NotDone(problem)

type t = {
  status: Signal.t<status>,
  /** Never rejects. The function shows the answers that came with the reply, on
      every page of the screen. `false`, and nothing written, if it could not. */
  send: (~context: string, JSON.t) => promise<(outcome, unit => bool)>,
  /** Whether the person has gone on to another screen, or been sent away. */
  isLeft: unit => bool,
}

let onServer = (): t => {
  status: Signal.make(Settled),
  send: (~context as _, _) => Promise.make((_, _) => ()),
  isLeft: () => false,
}
