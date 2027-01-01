/* One ticket: its messages, and what the viewer can do with it. */

type data = {ticket: Ticket.t, people: Ticket.people}
type action = Live.Action.t<data, Ticket.command, Ticket.error>

let decide = (data, action, ~at) =>
  Ticket.decide(
    Some(data.ticket),
    {ticketId: data.ticket.id, action},
    {by: data.people.me, at, agents: data.people.agents},
  )

/* The page's data as it will be if the server agrees. */
let assume = (data, action, ~at) =>
  switch decide(data, action, ~at) {
  | Ok(ticket) => {...data, ticket}
  | Error(_) => data
  }

@val @scope("document") external activeElement: Dom.element = "activeElement"
@val @scope("document") external body: Dom.element = "body"
@send external isVisible: Dom.element => bool = "checkVisibility"
@send external focus: Dom.element => unit = "focus"

/* A button that has done its work goes away, or its form is hidden. Whoever pressed
 it with the keyboard goes on from the heading, and not from the top of the page. */
let keepFocus = heading =>
  if activeElement === body || !isVisible(activeElement) {
    View.Ref.peek(heading)->Option.forEach(focus)
  }

module Assign = {
  @xote.component
  let make = (~page: Live.Page.t<data>, ~action: action, ~heading: View.Ref.t) => {
    let {ticket, people} = Signal.peek(page.data)
    let me = Ticket.personOf(people.me)
    let canAssign = (data, agent: Ticket.person) =>
      decide(data, Assign({agentId: agent.id}), ~at=0.)->Result.isOk
    let isForMe = page->Live.Page.select(canAssign(_, me))
    let others = people.agents->Array.filter(agent => agent.id != me.id)
    let isAllowed =
      page->Live.Page.select(data => others != [] && people.agents->Array.some(canAssign(data, _)))
    let choice = Signal.make(others[0]->Option.mapOr("", agent => agent.id))
    let assign = agentId => {
      let what = Ticket.Assign({agentId: agentId})
      let at = Date.now()
      action.run({ticketId: ticket.id, action: what}, ~assume=assume(_, what, ~at))
      keepFocus(heading)
    }
    <div class="action">
      {if Signal.get(isForMe) {
        <Live.Form.Button label="Assign to me" state=action.state onClick={() => assign(me.id)} />
      } else {
        View.null()
      }}
      <Live.Form
        class="inline"
        hidden={() => !Signal.get(isAllowed)}
        onSubmit={() => assign(Signal.peek(choice))}
      >
        <Live.Form.Choice
          label="Assign to"
          name="agent"
          choices={others->Array.map(agent => (agent.id, agent.name))}
          chosen=choice
        />
        <Live.Form.Button label="Assign" class="plain" state=action.state />
      </Live.Form>
    </div>
  }
}

module ChangePriority = {
  @xote.component
  let make = (~page: Live.Page.t<data>, ~action: action) => {
    let {ticket} = Signal.peek(page.data)
    let isAllowed =
      page->Live.Page.select(data =>
        Ticket.priorities->Array.some(priority =>
          decide(data, SetPriority({priority: priority}), ~at=0.)->Result.isOk
        )
      )
    let choice = Signal.make(ticket.priority)
    let submit = () => {
      let what = Ticket.SetPriority({priority: Signal.peek(choice)})
      let at = Date.now()
      action.run({ticketId: ticket.id, action: what}, ~assume=assume(_, what, ~at))
    }
    <div class="action">
      <Live.Form class="inline" hidden={() => !Signal.get(isAllowed)} onSubmit=submit>
        <Live.Form.Choice
          label="Change priority to" name="new-priority" choices=TicketText.priorities chosen=choice
        />
        <Live.Form.Button label="Change" class="plain" state=action.state />
      </Live.Form>
    </div>
  }
}

module CloseTicket = {
  @xote.component
  let make = (~page: Live.Page.t<data>, ~action: action, ~heading: View.Ref.t) => {
    let {ticket} = Signal.peek(page.data)
    let isAllowed = page->Live.Page.select(data => decide(data, Close, ~at=0.)->Result.isOk)
    let close = () =>
      action.run({ticketId: ticket.id, action: Close}, ~onDone=() => keepFocus(heading))
    <div class="action">
      {if Signal.get(isAllowed) {
        <Live.Form.Button label="Close ticket" class="plain" state=action.state onClick=close />
      } else {
        View.null()
      }}
    </div>
  }
}

module ReplyForm = {
  @xote.component
  let make = (~page: Live.Page.t<data>) => {
    let {ticket} = Signal.peek(page.data)
    let action = page->Live.Page.action(Api.commands)
    let {state} = action
    let isOpen = page->Live.Page.select(data => data.ticket.status != Closed)
    let text = Signal.make("")
    /* Problems show once the person has tried to send. */
    let hasTried = Signal.make(false)
    let problems = Computed.make(() =>
      Signal.get(hasTried) ? Ticket.replyProblems(Signal.get(text)) : []
    )
    let submit = () => {
      Signal.set(hasTried, true)
      if Signal.peek(problems) == [] {
        action.run({ticketId: ticket.id, action: Reply({text: Signal.peek(text)})})
      }
    }
    /* Not `onDone`, which is skipped for somebody who is leaving: they can come
     back to this form, and would send the reply again. */
    View.onMount(() =>
      Effect.run(() => {
        if Signal.get(state) == Done {
          Signal.batch(
            () => {
              Signal.set(hasTried, false)
              Signal.set(text, "")
            },
          )
        }
        None
      })
    )
    /* The ticket can be closed under somebody who is writing. What they wrote, and
     the answer to it, must not vanish with the reason for the refusal. */
    let isNeeded = Computed.make(() => {
      let isWritten = Signal.get(text) != ""
      let isRefused = switch Signal.get(state) {
      | Refused(_) | NotDone(_) | Sending => true
      | Idle | Done => false
      }
      Signal.get(isOpen) || isWritten || isRefused
    })
    <Live.Form class="stack" hidden={() => !Signal.get(isNeeded)} onSubmit=submit>
      <Live.Form.Field
        label="Reply"
        name="reply"
        text
        state
        problem={() => Signal.get(problems)->TicketText.problem(ReplyText)}
        rows=4
      />
      <Live.Form.Button label="Send reply" state />
      <Live.Outcome state refused=TicketText.error />
    </Live.Form>
  }
}

module Content = {
  @xote.component
  let make = (~page: Live.Page.t<data>) => {
    let heading = View.Ref.make()
    /* One for all the buttons, so that commands are sent in the order of the clicks:
     a ticket closed before it is assigned cannot be assigned. */
    let action = page->Live.Page.action(Api.commands)
    /* Messages are only added, so the position of one is its name for good. */
    let positions =
      page->Live.Page.select(data => data.ticket.messages->Array.mapWithIndex((_, i) => i))
    <main>
      <h1 ref=heading tabIndex={-1}> {Signal.get(page.data).ticket.subject} </h1>
      <dl class="facts">
        <dt> {"Status"} </dt>
        <dd> {TicketText.status(Signal.get(page.data).ticket.status)} </dd>
        <dt> {"Priority"} </dt>
        <dd id="priority"> {TicketText.priority(Signal.get(page.data).ticket.priority)} </dd>
        <dt> {"Customer"} </dt>
        <dd> {Signal.get(page.data).ticket.customer.name} </dd>
        <dt> {"Assigned to"} </dt>
        <dd id="assignee"> {TicketText.assignee(Signal.get(page.data).ticket.assignee)} </dd>
      </dl>
      <div class="actions">
        <Assign page action heading />
        <ChangePriority page action />
        <CloseTicket page action heading />
      </div>
      <Live.Outcome state=action.state refused=TicketText.error />
      <ol class="messages">
        <View.For
          each={MaybeSignal.reactive(positions)}
          by={position => Int.toString(position)}
          render={position =>
            switch Signal.peek(page.data).ticket.messages[position] {
            | None => View.null()
            | Some(message) =>
              <li>
                <p class="quiet"> {`${message.author.name} · ${TicketText.time(message.at)}`} </p>
                <p class="text"> {message.text} </p>
              </li>
            }}
        />
      </ol>
      <ReplyForm page />
    </main>
  }
}

let screen = id =>
  Live.Screen.make(
    ~title=data => data.ticket.subject,
    ~needs=Live.Needs.both(
      Live.Needs.ask(Api.ticket, id),
      Live.Needs.ask(Api.people, ()),
    )->Live.Needs.map(((ticket, people)) => {ticket, people}),
    ~view=page => <Content page />,
  )
