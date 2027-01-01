/* Today's places, voting, proposing and withdrawing. */

@send external focus: Dom.element => unit = "focus"

let words = (error: Poll.error) =>
  switch error {
  | NameMissing => "Which place?"
  | NameTooLong => `Keep it under ${Int.toString(Poll.longestName + 1)} characters.`
  | AlreadyProposed => "Somebody has proposed that already."
  | PlaceGone => "That place is not in today's poll any more."
  | NotYours => "Only the person who proposed a place can withdraw it."
  | HasVotes => "Somebody else has voted for it, so it stays."
  }

let votes = count => count == 1 ? "1 vote" : `${Int.toString(count)} votes`

let status = (status: Live.Connection.status) =>
  switch status {
  | Settled => ""
  | Loading => "Loading…"
  | Offline => "The server cannot be reached. Trying again…"
  | Outdated => "A new version is out. Reload the page to go on."
  }

module Place = {
  @xote.component
  let make = (
    ~page: Live.Page.t<Poll.t>,
    ~action: Live.Action.t<Poll.t, Poll.command, Poll.error>,
    ~id: string,
    ~heading: View.Ref.t,
  ) => {
    let read = (fn, ~orElse) =>
      Signal.get(page.data).places->Array.find(place => place.id == id)->Option.mapOr(orElse, fn)
    let isMine = Computed.make(() => read(place => place.hasMyVote, ~orElse=false))
    let withdraw = () =>
      action.run(Withdraw({placeId: id}), ~onDone=() =>
        View.Ref.peek(heading)->Option.forEach(focus)
      )
    <div class={() => Signal.get(isMine) ? "place mine" : "place"}>
      <div class="what">
        <strong> {read(place => place.name, ~orElse="")} </strong>
        <span class="quiet">
          {read(place => `proposed by ${place.proposedBy.name}`, ~orElse="")}
        </span>
      </div>
      <span class="mark"> {Signal.get(isMine) ? "Your vote" : ""} </span>
      <span class="count"> {read(place => votes(Poll.votes(place)), ~orElse="")} </span>
      <Live.Form.Button
        label="Vote"
        state=action.state
        attrs=[
          ("aria-label", () => `Vote for ${read(place => place.name, ~orElse="")}`),
          ("aria-pressed", () => Signal.get(isMine) ? "true" : "false"),
        ]
        onClick={() =>
          if !Signal.peek(isMine) {
            action.run(Vote({placeId: id}), ~assume=Poll.voted(_, id))
          }}
      />
      <Live.Form.Button
        label="Withdraw"
        state=action.state
        class="plain"
        attrs=[("aria-label", () => `Withdraw ${read(place => place.name, ~orElse="")}`)]
        hidden={() => Poll.check(Signal.get(page.data), Withdraw({placeId: id}))->Result.isError}
        onClick=withdraw
      />
    </div>
  }
}

module Propose = {
  @xote.component
  let make = (~page: Live.Page.t<Poll.t>) => {
    let action = page->Live.Page.action(Api.commands)
    let {state} = action
    let name = Signal.make("")
    let propose = () =>
      action.run(Propose({name: Signal.peek(name)}), ~onDone=() => Signal.set(name, ""))
    <Live.Form class="propose" onSubmit=propose>
      <Live.Form.Field
        label="Propose a place" name="place" text=name state attrs=[("autocomplete", () => "off")]
      />
      <Live.Form.Button label="Propose" state />
      <Live.Outcome state refused=words />
    </Live.Form>
  }
}

module Content = {
  @xote.component
  let make = (~page: Live.Page.t<Poll.t>) => {
    /* One for all places, for voting and withdrawing, so that commands are sent in
     the order of the clicks. */
    let action = page->Live.Page.action(Api.commands)
    let heading = View.Ref.make()
    let ids = page->Live.Page.select(poll => poll.places->Array.map(place => place.id))
    <main>
      <header>
        <span> {`Signed in as ${Signal.get(page.data).me.name}`} </span>
        <form method="post" action="/sign-out">
          <button class="plain"> {"Sign out"} </button>
        </form>
      </header>
      <p class="quiet" role="status"> {status(Signal.get(page.status))} </p>
      <h1 ref=heading tabIndex={-1}> {"Where do we eat?"} </h1>
      <p class="quiet"> {`The poll of ${Signal.get(page.data).day}`} </p>
      <p class="quiet" hidden={() => Signal.get(ids) != []}>
        {"Nobody has proposed a place yet."}
      </p>
      <ul>
        <View.For
          each={MaybeSignal.reactive(ids)}
          by={id => id}
          render={id =>
            <li>
              <Place page action id heading />
            </li>}
        />
      </ul>

      /* Not in the row: a refused vote is most often for a place that has gone. */
      <Live.Outcome state=action.state refused=words />
      <Propose page />
    </main>
  }
}

let screen = Live.Screen.make(
  ~title=_ => "Today's poll",
  ~needs=Live.Needs.ask(Api.today, ()),
  ~view=page => <Content page />,
)
