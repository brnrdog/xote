/* One ticket: its messages, and what the viewer can do with it. */

type data = {ticket: Ticket.t, desk: Ticket.desk}

let decide = (data, action, ~at) =>
  Ticket.decide(
    Some(data.ticket),
    {ticketId: data.ticket.id, action},
    {by: data.desk.me, at, agents: data.desk.agents},
  )

/* The page's data as it will be if the server agrees. */
let assume = (data, action, ~at) =>
  switch decide(data, action, ~at) {
  | Ok(ticket) => {...data, ticket}
  | Error(_) => data
  }

module AssignToMe = {
  @xote.component
  let make = (~page: Kit.Page.t<data>) => {
    let {ticket, desk} = Signal.peek(page.data)
    let assign = Ticket.Assign({agentId: Ticket.personOf(desk.me).id})
    let action = page->Kit.Page.action(Api.commands)
    let isAllowed = page->Kit.Page.select(data => decide(data, assign, ~at=0.)->Result.isOk)
    <div>
      {if Signal.get(isAllowed) {
        <button
          type_="button"
          onClick={_ => {
            let at = Date.now()
            action.run(
              {ticketId: ticket.id, action: assign},
              ~assume=data => assume(data, assign, ~at),
            )
          }}>
          {"Assign to me"}
        </button>
      } else {
        View.null()
      }}
      <Kit.Outcome state=action.state refused=TicketText.error />
    </div>
  }
}

module CloseTicket = {
  @xote.component
  let make = (~page: Kit.Page.t<data>) => {
    let {ticket} = Signal.peek(page.data)
    let action = page->Kit.Page.action(Api.commands)
    let isAllowed = page->Kit.Page.select(data => decide(data, Close, ~at=0.)->Result.isOk)
    <div>
      {if Signal.get(isAllowed) {
        <button
          type_="button"
          disabled={() => Signal.get(action.state) == Sending}
          onClick={_ => action.run({ticketId: ticket.id, action: Close})}>
          {"Close ticket"}
        </button>
      } else {
        View.null()
      }}
      <Kit.Outcome state=action.state refused=TicketText.error />
    </div>
  }
}

@get external target: Dom.event => {..} = "target"
@get external currentTarget: Dom.event => {..} = "currentTarget"
@send external preventDefault: Dom.event => unit = "preventDefault"

module ReplyForm = {
  @xote.component
  let make = (~page: Kit.Page.t<data>) => {
    let {ticket} = Signal.peek(page.data)
    let action = page->Kit.Page.action(Api.commands)
    let isOpen = page->Kit.Page.select(data => data.ticket.status != Closed)
    /* The field holds the text and this follows it. Binding the field's `value`
       would empty it at hydration, under somebody who had begun to type. */
    let text = Signal.make("")
    /* Problems show once the person has tried to send. */
    let hasTried = Signal.make(false)
    let problem = Computed.make(() =>
      Signal.get(hasTried)
        ? Ticket.replyProblems(Signal.get(text))->Array.map(((_, message)) => message)->Array.join(" ")
        : ""
    )
    let submit = event => {
      preventDefault(event)
      let form = currentTarget(event)
      Signal.set(text, form["elements"]["reply"]["value"])
      Signal.set(hasTried, true)
      if Ticket.replyProblems(Signal.peek(text)) == [] {
        action.run({ticketId: ticket.id, action: Reply({text: Signal.peek(text)})}, ~onDone=() => {
          Signal.batch(() => {
            Signal.set(hasTried, false)
            Signal.set(text, "")
          })
          form["reset"]()
        })
      }
    }
    /* The ticket can be closed under somebody who is writing. What they wrote, and
       the answer to it, must not vanish with the reason for the refusal. */
    let isNeeded = Computed.make(() => {
      let isWritten = Signal.get(text) != ""
      let isRefused = switch Signal.get(action.state) {
      | Refused(_) | Unsent(_) | Sending => true
      | Idle | Done => false
      }
      Signal.get(isOpen) || isWritten || isRefused
    })
    <form class="stack" hidden={() => !Signal.get(isNeeded)} onSubmit=submit>
      <label for_="reply"> {"Reply"} </label>
      <textarea
        id="reply"
        name="reply"
        rows=4
        readOnly={() => Signal.get(action.state) == Sending}
        onInput={event => Signal.set(text, target(event)["value"])}
        attrs=[
          ("aria-describedby", MaybeSignal.static("reply-problem")),
          ("aria-invalid", MaybeSignal.reactive(Computed.make(() => Signal.get(problem) != "" ? "true" : "false"))),
        ]
      />
      <p id="reply-problem" class="outcome" role="alert"> {Signal.get(problem)} </p>
      <button type_="submit" disabled={() => Signal.get(action.state) == Sending}>
        {"Send reply"}
      </button>
      <Kit.Outcome state=action.state refused=TicketText.error />
    </form>
  }
}

module Content = {
  @xote.component
  let make = (~page: Kit.Page.t<data>) => {
    let messages = page->Kit.Page.select(data => data.ticket.messages)
    <main>
      <h1> {Signal.get(page.data).ticket.subject} </h1>
      <dl class="facts">
        <dt> {"Status"} </dt>
        <dd> {TicketText.status(Signal.get(page.data).ticket.status)} </dd>
        <dt> {"Customer"} </dt>
        <dd> {Signal.get(page.data).ticket.customer.name} </dd>
        <dt> {"Assigned to"} </dt>
        <dd id="assignee"> {TicketText.assignee(Signal.get(page.data).ticket.assignee)} </dd>
      </dl>
      <div class="actions">
        <AssignToMe page />
        <CloseTicket page />
      </div>
      <ol class="messages">
        <View.For
          each={MaybeSignal.reactive(messages)}
          by={message => `${message.author.id} ${Float.toString(message.at)}`}
          render={message =>
            <li>
              <p class="quiet"> {`${message.author.name} · ${TicketText.time(message.at)}`} </p>
              <p class="text"> {message.text} </p>
            </li>}
        />
      </ol>
      <ReplyForm page />
    </main>
  }
}

let screen = id =>
  Kit.Screen.make(
    ~title=data => data.ticket.subject,
    ~needs=Kit.Needs.both(Kit.Needs.ask(Api.ticket, id), Kit.Needs.ask(Api.desk, ()))->Kit.Needs.map(((
      ticket,
      desk,
    )) => {ticket, desk}),
    ~view=page => <Content page />,
  )
