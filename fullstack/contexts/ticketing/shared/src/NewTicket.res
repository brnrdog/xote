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
  let make = (~page: Kit.Page.t<Ticket.people>) => {
    let action = page->Kit.Page.action(Api.commands)
    let {state} = action
    let subject = Signal.make("")
    let text = Signal.make("")
    let priority = View.Ref.make()
    /* One id for this form, however often it is sent. */
    let id = Lazy.make(newId)
    let draft = () => {
      Ticket.subject: Signal.get(subject),
      text: Signal.get(text),
      priority: TicketForm.PriorityChoice.chosen(priority)->Option.getOr(Normal),
    }
    /* Problems show once the person has tried to send. */
    let hasTried = Signal.make(false)
    let problems = Computed.make(() => Signal.get(hasTried) ? Ticket.draftProblems(draft()) : [])
    let submit = event => {
      TicketForm.preventDefault(event)
      Signal.set(hasTried, true)
      if Signal.peek(problems) == [] {
        let ticketId = Lazy.get(id)
        action.run({ticketId, action: OpenNew(draft())}, ~onDone=() =>
          Router.push(TicketUrl.ticket(ticketId), ())
        )
      }
    }
    <form class="stack" onSubmit=submit>
      <TicketForm.Field
        name="subject" label="Subject" text=subject field=Subject problems state rows=1
      />
      <TicketForm.Field
        name="text" label="What is the problem?" text field=Text problems state rows=6
      />
      <div class="field">
        <TicketForm.PriorityChoice
          id="priority" label="Priority" element=priority initial=Normal
        />
      </div>
      <TicketForm.Button label="Open ticket" state />
      <Kit.Outcome state refused=TicketText.error />
    </form>
  }
}

module Content = {
  @xote.component
  let make = (~page: Kit.Page.t<Ticket.people>) =>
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

let screen = Kit.Screen.make(
  ~title=_ => "New ticket",
  ~needs=Kit.Needs.ask(Api.people, ()),
  ~view=page => <Content page />,
)
