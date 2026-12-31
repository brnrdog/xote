/* One room: its latest messages, and a field for the next one. */

@send external preventDefault: Dom.event => unit = "preventDefault"
@send external focus: Dom.element => unit = "focus"
@get external value: Dom.element => string = "value"
@set external setValue: (Dom.element, string) => unit = "value"
@set external setScrollTop: (Dom.element, int) => unit = "scrollTop"
@send external scrollIntoView: Dom.element => unit = "scrollIntoView"
@val @scope("document") external byId: string => Null.t<Dom.element> = "getElementById"
@val @scope("crypto") external randomUUID: unit => string = "randomUUID"

let time: float => string = %raw(`at =>
  new Date(at).toLocaleString([], { weekday: "short", hour: "2-digit", minute: "2-digit" })`)

let words = (error: Message.error) =>
  switch error {
  | TextMissing => "Write something first."
  | TextTooLong => `Keep it under ${Int.toString(Message.longestText + 1)} characters.`
  }

let status = (status: Kit.Connection.status) =>
  switch status {
  | Settled => ""
  | Loading => "Loading…"
  | Offline => "The server cannot be reached. Trying again…"
  | Outdated => "A new version is out. Reload the page to go on."
  }

module Row = {
  @xote.component
  let make = (~message: Message.t, ~isMine: bool, ~isLive: Signal.t<bool>) =>
    <div id=message.id class={isMine ? "message mine" : "message"}>
      <strong> {message.author} </strong>
      <span class="quiet">
        {switch message.sentAt {
        | None => "sending…"
        /* Only the browser knows the reader's time zone. */
        | Some(at) => Signal.get(isLive) ? time(at) : ""
        }}
      </span>
      <p> {message.text} </p>
    </div>
}

module Compose = {
  @xote.component
  let make = (
    ~page: Kit.Page.t<Message.latest>,
    ~room: Message.room,
    ~isLive: Signal.t<bool>,
    ~log: View.Ref.t,
  ) => {
    /* One action, so that messages arrive in the order they were written. */
    let action = page->Kit.Page.action(Api.commands)
    let field = View.Ref.make()
    let unsent = ref([])
    let isTooLong = Signal.make(false)

    let submit = event => {
      preventDefault(event)
      View.Ref.peek(field)->Option.forEach(field => {
        focus(field)
        let id = randomUUID()
        switch Message.check(Send({id, room, text: value(field)})) {
        | Error(TextMissing) => ()
        /* The field takes no such text from the keyboard, but `takeBack` can make one. */
        | Error(TextTooLong) => Signal.set(isTooLong, true)
        | Ok(Send({text}) as command) =>
          Signal.set(isTooLong, false)
          setValue(field, "")
          unsent := [...unsent.contents, (id, text)]
          action.run(
            command,
            ~assume=Message.sent(_, command),
            ~onDone=() => unsent := unsent.contents->Array.filter(((other, _)) => other != id),
          )
          /* To the end, also for somebody who was reading older messages. */
          View.Ref.peek(log)->Option.forEach(setScrollTop(_, 0))
        }
      })
    }

    /* What was not sent goes back into the field, before what was typed since. If only
       the reply was lost, the message is in the list, and would be sent twice. */
    let takeBack = field => {
      let {messages} = Signal.peek(page.data)
      let isThere = ((id, _)) => messages->Array.some(message => message.id == id)
      let lost = unsent.contents->Array.filter(message => !isThere(message))
      let texts = [...lost->Array.map(((_, text)) => text), value(field)]
      unsent := []
      setValue(field, texts->Array.filter(text => text != "")->Array.join(" "))
    }
    View.onMount(() =>
      Effect.run(() => {
        switch Signal.get(action.state) {
        | NotDone(_) => View.Ref.peek(field)->Option.forEach(takeBack)
        | Idle | Sending | Done | Refused(_) => ()
        }
        None
      })
    )

    <form class="compose" onSubmit=submit>
      <input
        ref=field
        name="text"
        ariaLabel={`Message to ${Message.roomName(room)}`}
        placeholder="Write a message"
        maxLength=Message.longestText
        autoComplete="off"
      />
      <button disabled={() => !Signal.get(isLive)}> {"Send"} </button>
      <Kit.Outcome state=action.state refused=words />
      <p class="outcome" role="alert"> {Signal.get(isTooLong) ? words(TextTooLong) : ""} </p>
    </form>
  }
}

module Content = {
  @xote.component
  let make = (~page: Kit.Page.t<Message.latest>, ~room: Message.room, ~count: int) => {
    /* Fixed for this page: it is loaded again when somebody else joins here. */
    let {me, messages: atFirst} = Signal.peek(page.data)
    let messages = page->Kit.Page.select(latest => latest.messages)
    let log = View.Ref.make()
    /* Off until the script runs: nobody receives a command before that. */
    let isLive = Signal.make(false)
    View.onMount(() => {
      Signal.set(isLive, true)
      /* After "Show older": to the message that was the first one before. */
      if count > Message.step {
        atFirst[Array.length(atFirst) - (count - Message.step)]->Option.forEach(({id}) =>
          byId(id)->Null.toOption->Option.forEach(scrollIntoView)
        )
      }
    })
    <main>
      <header>
        <nav ariaLabel="Rooms">
          {View.fragment(
            Message.rooms->Array.map(other =>
              <Router.Link
                to={`/${Message.roomName(other)}`}
                attrs={other == room ? [("aria-current", "page")] : []}
              >
                {View.text(`#${Message.roomName(other)}`)}
              </Router.Link>
            ),
          )}
        </nav>
        <form method="post" action="/leave">
          <span class="quiet"> {me} </span>
          <button class="plain"> {"Leave"} </button>
        </form>
      </header>
      <h1> {`#${Message.roomName(room)}`} </h1>
      <p class="quiet" role="status"> {status(Signal.get(page.status))} </p>
      /* It keeps to the newest message by itself: see `.log` in chat.css. */
      <div ref=log class="log" role="log" tabIndex=0 ariaLabel="Messages">
        <div>
          <p class="older" hidden={() => !Signal.get(page.data).hasOlder}>
            <Router.Link
              to={`/${Message.roomName(room)}?show=${Int.toString(count + Message.step)}`}
            >
              {View.text("Show older")}
            </Router.Link>
          </p>
          <ul>
            <View.For
              each={MaybeSignal.reactive(messages)}
              by={message => message.id}
              render={message => <li> <Row message isMine={message.author == me} isLive /> </li>}
            />
          </ul>
        </div>
      </div>
      <Compose page room isLive log />
    </main>
  }
}

let screen = (~room, ~count) =>
  Kit.Screen.make(
    ~title=_ => `#${Message.roomName(room)}`,
    ~needs=Kit.Needs.ask(Api.latestIn, {room, count}),
    ~view=page => <Content page room count />,
  )
