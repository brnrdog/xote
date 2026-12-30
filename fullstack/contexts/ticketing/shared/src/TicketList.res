/* The list of tickets, with filters kept in the address. */

type data = array<Ticket.summary>

module Filters = {
  @xote.component
  let make = (~filter: Ticket.filter) => {
    let link = (label, status) => {
      let isOn = filter.status == status
      <Router.Link
        to={TicketUrl.list({status: status})} attrs=[("aria-current", isOn ? Some("true") : None)]>
        {View.text(label)}
      </Router.Link>
    }
    <nav class="filters" ariaLabel="Filter tickets">
      {link("All", None)}
      {link("Open", Some(Open))}
      {link("Closed", Some(Closed))}
    </nav>
  }
}

module Row = {
  @xote.component
  let make = (~ticket: Ticket.summary) =>
    <article class="ticket-row">
      <Router.Link to={TicketUrl.ticket(ticket.id)}> {View.text(ticket.subject)} </Router.Link>
      <span class="badge"> {TicketText.status(ticket.status)} </span>
      <p class="quiet">
        {`${ticket.customer.name} · assigned to ${TicketText.assignee(ticket.assignee)} · ${TicketText.time(ticket.updatedAt)}`}
      </p>
    </article>
}

module Content = {
  @xote.component
  let make = (~page: Kit.Page.t<data>, ~filter: Ticket.filter) => {
    let isEmpty = page->Kit.Page.select(tickets => tickets == [])
    <main>
      <h1> {"Tickets"} </h1>
      <Filters filter />
      {if Signal.get(isEmpty) {
        <p class="empty"> {"No tickets here."} </p>
      } else {
        View.null()
      }}
      <ul class="tickets">
        <View.For
          each={MaybeSignal.reactive(page.data)}
          by={ticket => ticket.id}
          render={ticket => <li> <Row ticket /> </li>}
        />
      </ul>
    </main>
  }
}

let screen = filter =>
  Kit.Screen.make(
    ~title=_ => "Tickets",
    ~needs=Kit.Needs.ask(Api.tickets, filter),
    ~view=page => <Content page filter />,
  )
