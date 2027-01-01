/* The list of tickets, with filters kept in the address. */

type data = {tickets: array<Ticket.summary>, people: Ticket.people}

module Filters = {
  let links = (~label, ~filter, choices) =>
    <nav class="filters" ariaLabel=label>
      {View.fragment(
        choices->Array.map(((name, choice)) =>
          <Router.Link
            to={TicketUrl.list(choice)}
            attrs=[("aria-current", choice == filter ? Some("true") : None)]
          >
            {View.text(name)}
          </Router.Link>
        ),
      )}
    </nav>

  @xote.component
  let make = (~filter: Ticket.filter, ~me: Ticket.actor) =>
    <div>
      {links(
        ~label="Status",
        ~filter,
        [
          ("All", {...filter, status: None}),
          ("Open", {...filter, status: Some(Open)}),
          ("Closed", {...filter, status: Some(Closed)}),
        ],
      )}
      {links(
        ~label="Priority",
        ~filter,
        [
          ("Any", {...filter, priority: None}),
          ...Ticket.priorities->Array.map(priority => (
            TicketText.priority(priority),
            {...filter, priority: Some(priority)},
          )),
        ],
      )}
      {switch me {
      | Customer(_) => View.null()
      | Agent(_) =>
        links(
          ~label="Assigned to",
          ~filter,
          [
            ("Anyone", {...filter, assignment: None}),
            ("Me", {...filter, assignment: Some(Me)}),
            ("Nobody", {...filter, assignment: Some(Unassigned)}),
          ],
        )
      }}
    </div>
}

@get external value: Dom.element => string = "value"
@send external preventDefault: Dom.event => unit = "preventDefault"

/* An ordinary form that leads to the same address with or without a script. */
module Search = {
  @xote.component
  let make = (~filter: Ticket.filter) => {
    let field = View.Ref.make()
    /* The other filters, which a search keeps. */
    let kept =
      [
        (TicketUrl.status, filter.status->Option.map(TicketCodec.statusName(_))),
        (TicketUrl.priority, filter.priority->Option.map(TicketCodec.priorityName(_))),
        (TicketUrl.assignee, filter.assignment->Option.map(TicketCodec.assignmentName(_))),
      ]->Array.filterMap(((name, value)) =>
        value->Option.map(value => <input type_="hidden" name value />)
      )
    let submit = event => {
      preventDefault(event)
      View.Ref.peek(field)->Option.forEach(field => {
        let text = value(field)->String.trim
        Router.push(TicketUrl.tickets, ~search=TicketUrl.search({...filter, text}), ())
      })
    }
    <form class="inline" role="search" action=TicketUrl.tickets method="get" onSubmit=submit>
      {View.fragment(kept)}
      <label for_="search"> {"Subject contains"} </label>
      <input ref=field id="search" type_="search" name=TicketUrl.text value=filter.text />
      <button type_="submit" class="plain"> {"Search"} </button>
    </form>
  }
}

module Row = {
  @xote.component
  let make = (~ticket: Ticket.summary) =>
    <article class="ticket-row">
      <Router.Link to={TicketUrl.ticket(ticket.id)}> {View.text(ticket.subject)} </Router.Link>
      <span class="badge"> {TicketText.status(ticket.status)} </span>
      <span class="badge"> {`${TicketText.priority(ticket.priority)} priority`} </span>
      <p class="quiet">
        {`${ticket.customer.name} · assigned to ${TicketText.assignee(
            ticket.assignee,
          )} · ${TicketText.time(ticket.updatedAt)}`}
      </p>
    </article>
}

module Content = {
  @xote.component
  let make = (~page: Live.Page.t<data>, ~filter: Ticket.filter) => {
    /* Fixed for this page: it is loaded again when somebody else signs in. */
    let {me} = Signal.peek(page.data).people
    let tickets = page->Live.Page.select(data => data.tickets)
    let isEmpty = page->Live.Page.select(data => data.tickets == [])
    <main>
      <div class="heading">
        <h1> {"Tickets"} </h1>
        {switch me {
        | Customer(_) =>
          <Router.Link to=TicketUrl.new class="button"> {View.text("New ticket")} </Router.Link>
        | Agent(_) => View.null()
        }}
      </div>
      <Filters filter me />
      <Search filter />
      {if Signal.get(isEmpty) {
        <p class="empty">
          {View.text(
            filter == Ticket.everything
              ? "No tickets yet."
              : "No tickets match. Try fewer filters.",
          )}
        </p>
      } else {
        View.null()
      }}
      <ul class="tickets">
        <View.For
          each={MaybeSignal.reactive(tickets)}
          by={ticket => ticket.id}
          render={ticket =>
            <li>
              <Row ticket />
            </li>}
        />
      </ul>
    </main>
  }
}

let screen = filter =>
  Live.Screen.make(
    ~title=_ => "Tickets",
    ~needs=Live.Needs.both(
      Live.Needs.ask(Api.tickets, filter),
      Live.Needs.ask(Api.people, ()),
    )->Live.Needs.map(((tickets, people)) => {tickets, people}),
    ~view=page => <Content page filter />,
  )
