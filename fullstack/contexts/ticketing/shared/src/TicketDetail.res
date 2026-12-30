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

@val @scope("document") external activeElement: Dom.element = "activeElement"
@val @scope("document") external body: Dom.element = "body"
@send external focus: Dom.element => unit = "focus"

/* A button that has done its work goes away. Whoever pressed it with the keyboard
   goes on from the heading, and not from the top of the page. */
let keepFocus = heading =>
  if activeElement === body {
    View.Ref.peek(heading)->Option.forEach(focus)
  }

module Assign = {
  @xote.component
  let make = (~page: Kit.Page.t<data>, ~heading: View.Ref.t) => {
    let {ticket, desk} = Signal.peek(page.data)
    let me = Ticket.personOf(desk.me)
    let action = page->Kit.Page.action(Api.commands)
    let canAssign = (data, agent: Ticket.person) =>
      decide(data, Assign({agentId: agent.id}), ~at=0.)->Result.isOk
    let others = page->Kit.Page.select(data =>
      data.desk.agents->Array.filter(agent => agent.id != me.id && canAssign(data, agent))
    )
    let isForMe = page->Kit.Page.select(canAssign(_, me))
    let chosen = View.Ref.make()
    let assign = agentId => {
      let what = Ticket.Assign({agentId: agentId})
      let at = Date.now()
      action.run({ticketId: ticket.id, action: what}, ~assume=assume(_, what, ~at))
      keepFocus(heading)
    }
    <div class="action">
      {if Signal.get(isForMe) {
        <button type_="button" onClick={_ => assign(me.id)}> {"Assign to me"} </button>
      } else {
        View.null()
      }}
      <form
        class="inline"
        hidden={() => Signal.get(others) == []}
        onSubmit={event => {
          TicketForm.preventDefault(event)
          View.Ref.peek(chosen)->Option.forEach(select => assign(TicketForm.value(select)))
        }}>
        <label for_="agent"> {"Assign to"} </label>
        <select ref=chosen id="agent">
          <View.For
            each={MaybeSignal.reactive(others)}
            by={agent => agent.id}
            render={agent => <option value=agent.id> {View.text(agent.name)} </option>}
          />
        </select>
        <button type_="submit" class="plain"> {"Assign"} </button>
      </form>
      <Kit.Outcome state=action.state refused=TicketText.error />
    </div>
  }
}

module CloseTicket = {
  @xote.component
  let make = (~page: Kit.Page.t<data>, ~heading: View.Ref.t) => {
    let {ticket} = Signal.peek(page.data)
    let action = page->Kit.Page.action(Api.commands)
    let isAllowed = page->Kit.Page.select(data => decide(data, Close, ~at=0.)->Result.isOk)
    let close = _ =>
      action.run({ticketId: ticket.id, action: Close}, ~onDone=() => keepFocus(heading))
    <div class="action">
      {if Signal.get(isAllowed) {
        <button
          type_="button"
          class="plain"
          disabled={() => Signal.get(action.state) == Sending}
          onClick=close>
          {"Close ticket"}
        </button>
      } else {
        View.null()
      }}
      <Kit.Outcome state=action.state refused=TicketText.error />
    </div>
  }
}

module ReplyForm = {
  @xote.component
  let make = (~page: Kit.Page.t<data>) => {
    let {ticket} = Signal.peek(page.data)
    let action = page->Kit.Page.action(Api.commands)
    let {state} = action
    let isOpen = page->Kit.Page.select(data => data.ticket.status != Closed)
    let text = Signal.make("")
    /* Problems show once the person has tried to send. */
    let hasTried = Signal.make(false)
    let problems = Computed.make(() =>
      Signal.get(hasTried) ? Ticket.replyProblems(Signal.get(text)) : []
    )
    let submit = event => {
      TicketForm.preventDefault(event)
      Signal.set(hasTried, true)
      if Signal.peek(problems) == [] {
        action.run({ticketId: ticket.id, action: Reply({text: Signal.peek(text)})}, ~onDone=() =>
          Signal.batch(() => {
            Signal.set(hasTried, false)
            Signal.set(text, "")
          })
        )
      }
    }
    /* The ticket can be closed under somebody who is writing. What they wrote, and
       the answer to it, must not vanish with the reason for the refusal. */
    let isNeeded = Computed.make(() => {
      let isWritten = Signal.get(text) != ""
      let isRefused = switch Signal.get(state) {
      | Refused(_) | Unsent(_) | Sending => true
      | Idle | Done => false
      }
      Signal.get(isOpen) || isWritten || isRefused
    })
    <form class="stack" hidden={() => !Signal.get(isNeeded)} onSubmit=submit>
      <TicketForm.Field name="reply" label="Reply" text field=ReplyText problems state rows=4 />
      <TicketForm.Send label="Send reply" state />
      <Kit.Outcome state refused=TicketText.error />
    </form>
  }
}

module Content = {
  @xote.component
  let make = (~page: Kit.Page.t<data>) => {
    let heading = View.Ref.make()
    let messages = page->Kit.Page.select(data => data.ticket.messages)
    <main>
      <h1 ref=heading tabIndex={-1}> {Signal.get(page.data).ticket.subject} </h1>
      <dl class="facts">
        <dt> {"Status"} </dt>
        <dd> {TicketText.status(Signal.get(page.data).ticket.status)} </dd>
        <dt> {"Customer"} </dt>
        <dd> {Signal.get(page.data).ticket.customer.name} </dd>
        <dt> {"Assigned to"} </dt>
        <dd id="assignee"> {TicketText.assignee(Signal.get(page.data).ticket.assignee)} </dd>
      </dl>
      <div class="actions">
        <Assign page heading />
        <CloseTicket page heading />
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
