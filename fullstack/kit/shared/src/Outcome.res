let problemText = (problem: Action.problem) =>
  switch problem {
  | Unreachable => "The server did not reply. Your change may have been made: check before you repeat it."
  | Outdated => "This page is out of date. Reload it and try again."
  | Denied(NotSignedIn) => "You are no longer signed in."
  | Denied(Forbidden | NotFound) => "You are not allowed to do that."
  | Denied(Failed(reference)) | Crashed(reference) =>
    `Something went wrong and your change was not made. Reference: ${reference}`
  }

type props<'error> = {state: Signal.t<Action.state<'error>>, refused: 'error => string}

let make = ({state, refused}) =>
  <p class="outcome" role="alert">
    {View.signalText(() =>
      switch Signal.get(state) {
      | Idle | Sending | Done => ""
      | Refused(error) => refused(error)
      | Unsent(problem) => problemText(problem)
      }
    )}
  </p>
