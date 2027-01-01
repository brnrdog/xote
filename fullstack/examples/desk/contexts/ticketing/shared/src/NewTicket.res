/* The form a customer opens a ticket with. */

@val @scope("crypto") external fillWithRandom: Uint8Array.t => unit = "getRandomValues"

let newId = () => {
  let bytes = Uint8Array.fromLength(16)
  fillWithRandom(bytes)
  Array.fromInitializer(~length=16, i =>
    bytes->TypedArray.get(i)->Option.getOr(0)->Int.toString(~radix=16)->String.padStart(2, "0")
  )->Array.join("")
}

module Form = {
  @xote.component
  let make = (~page: Live.Page.t<Ticket.people>) => {
    let action = page->Live.Page.action(Api.commands)
    let {state} = action
    let subject = Signal.make("")
    let text = Signal.make("")
    let priority = Signal.make(Ticket.Normal)
    /* One id for this form, however often it is sent. */
    let id = Lazy.make(newId)
    let draft = () => {
      Ticket.subject: Signal.get(subject),
      text: Signal.get(text),
      priority: Signal.get(priority),
    }
    /* Problems show once the person has tried to send. */
    let hasTried = Signal.make(false)
    let problems = Computed.make(() => Signal.get(hasTried) ? Ticket.draftProblems(draft()) : [])
    let submit = () => {
      Signal.set(hasTried, true)
      if Signal.peek(problems) == [] {
        let ticketId = Lazy.get(id)
        action.run({ticketId, action: OpenNew(draft())}, ~onDone=() =>
          Router.push(TicketUrl.ticket(ticketId), ())
        )
      }
    }
    <Live.Form class="stack" onSubmit=submit>
      <Live.Form.Field
        label="Subject"
        name="subject"
        text=subject
        state
        problem={() => Signal.get(problems)->TicketText.problem(Subject)}
      />
      <Live.Form.Field
        label="What is the problem?"
        name="text"
        text
        state
        problem={() => Signal.get(problems)->TicketText.problem(Text)}
        rows=6
      />
      <Live.Form.Choice
        label="Priority" name="priority" choices=TicketText.priorities chosen=priority
      />
      <Live.Form.Button label="Open ticket" state />
      <Live.Outcome state refused=TicketText.error />
    </Live.Form>
  }
}

module Content = {
  @xote.component
  let make = (~page: Live.Page.t<Ticket.people>) =>
    <main>
      <h1> {"New ticket"} </h1>

      /* Fixed for this page: it is loaded again when somebody else signs in. */
      {switch Signal.peek(page.data).me {
      | Customer(_) => <Form page />
      | Agent(_) =>
        <p>
          {View.text(TicketText.error(CustomersOnly) ++ " ")}
          <Router.Link to=TicketUrl.tickets> {View.text("Go to the tickets")} </Router.Link>
        </p>
      }}
    </main>
}

let screen = Live.Screen.make(
  ~title=_ => "New ticket",
  ~needs=Live.Needs.ask(Api.people, ()),
  ~view=page => <Content page />,
)
