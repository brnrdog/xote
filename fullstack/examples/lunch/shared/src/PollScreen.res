/* Today's places, voting, proposing and withdrawing. */

@send external preventDefault: Dom.event => unit = "preventDefault"
@send external focus: Dom.element => unit = "focus"
@get external value: Dom.element => string = "value"
@set external setValue: (Dom.element, string) => unit = "value"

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

let status = (status: Kit.Connection.status) =>
  switch status {
  | Settled => ""
  | Loading => "Loading…"
  | Offline => "The server cannot be reached. Trying again…"
  | Outdated => "A new version is out. Reload the page to go on."
  }

module Place = {
  @xote.component
  let make = (
    ~page: Kit.Page.t<Poll.t>,
    ~action: Kit.Action.t<Poll.t, Poll.command, Poll.error>,
    ~id: string,
    ~isLive: Signal.t<bool>,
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
        <span class="quiet"> {read(place => `proposed by ${place.proposedBy.name}`, ~orElse="")} </span>
      </div>
      <span class="mark"> {Signal.get(isMine) ? "Your vote" : ""} </span>
      <span class="count"> {read(place => votes(Poll.votes(place)), ~orElse="")} </span>
      <button
        type_="button"
        ariaLabel={() => `Vote for ${read(place => place.name, ~orElse="")}`}
        disabled={() => !Signal.get(isLive)}
        attrs=[
          (
            "aria-pressed",
            MaybeSignal.reactive(Computed.make(() => Signal.get(isMine) ? "true" : "false")),
          ),
        ]
        onClick={_ =>
          if !Signal.peek(isMine) {
            action.run(Vote({placeId: id}), ~assume=Poll.voted(_, id))
          }}
      >
        {"Vote"}
      </button>
      <button
        type_="button"
        class="plain"
        ariaLabel={() => `Withdraw ${read(place => place.name, ~orElse="")}`}
        disabled={() => !Signal.get(isLive)}
        hidden={() => Poll.check(Signal.get(page.data), Withdraw({placeId: id}))->Result.isError}
        onClick={_ => withdraw()}
      >
        {"Withdraw"}
      </button>
    </div>
  }
}

module Propose = {
  @xote.component
  let make = (~page: Kit.Page.t<Poll.t>, ~isLive: Signal.t<bool>) => {
    let action = page->Kit.Page.action(Api.commands)
    let field = View.Ref.make()
    let submit = event => {
      preventDefault(event)
      View.Ref.peek(field)->Option.forEach(field =>
        action.run(Propose({name: value(field)}), ~onDone=() => setValue(field, ""))
      )
    }
    <form class="propose" onSubmit=submit>
      <label for_="place"> {"Propose a place"} </label>
      <input
        ref=field
        id="place"
        name="place"
        autoComplete="off"
        readOnly={() => Signal.get(action.state) == Sending}
      />
      <button disabled={() => !Signal.get(isLive)}> {"Propose"} </button>
      <Kit.Outcome state=action.state refused=words />
    </form>
  }
}

module Content = {
  @xote.component
  let make = (~page: Kit.Page.t<Poll.t>) => {
    /* One for all places, for voting and withdrawing, so that commands are sent in
       the order of the clicks. */
    let action = page->Kit.Page.action(Api.commands)
    let heading = View.Ref.make()
    let ids = page->Kit.Page.select(poll => poll.places->Array.map(place => place.id))
    /* Off until the script runs: nobody receives a command before that. */
    let isLive = Signal.make(false)
    View.onMount(() => Signal.set(isLive, true))
    <main>
      <header>
        <span> {`Signed in as ${Signal.get(page.data).me.name}`} </span>
        <form method="post" action="/sign-out">
          <button class="plain"> {"Sign out"} </button>
        </form>
      </header>
      <p class="quiet" role="status"> {status(Signal.get(page.status))} </p>
      <h1 ref=heading tabIndex={-1}> {"Where do we have lunch?"} </h1>
      <p class="quiet"> {`The poll of ${Signal.get(page.data).day}`} </p>
      <p class="quiet" hidden={() => Signal.get(ids) != []}>
        {"Nobody has proposed a place yet."}
      </p>
      <ul>
        <View.For
          each={MaybeSignal.reactive(ids)}
          by={id => id}
          render={id => <li> <Place page action id isLive heading /> </li>}
        />
      </ul>
      /* Not in the row: a refused vote is most often for a place that has gone. */
      <Kit.Outcome state=action.state refused=words />
      <Propose page isLive />
    </main>
  }
}

let screen = Kit.Screen.make(
  ~title=_ => "Lunch poll",
  ~needs=Kit.Needs.ask(Api.today, ()),
  ~view=page => <Content page />,
)
