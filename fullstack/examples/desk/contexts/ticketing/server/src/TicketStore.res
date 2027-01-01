/* What Ticketing needs from storage, and two ways to have it. */

module Ticket = Ticketing.Ticket
module TicketCodec = Ticketing.TicketCodec

type t = {
  find: string => promise<option<Ticket.t>>,
  /* Those `visibleTo` may see, last changed first. */
  list: (~visibleTo: Ticket.actor, Ticket.filter) => promise<array<Ticket.summary>>,
  /* Stores what the rule makes of the ticket, unless it is an error. Nothing
   else changes the ticket in between, so the rule cannot wait. */
  update: (
    string,
    option<Ticket.t> => result<Ticket.t, Ticket.error>,
  ) => promise<result<Ticket.t, Ticket.error>>,
}

let memory = (): t => {
  let tickets: Map.t<string, Ticket.t> = Map.make()
  {
    find: async id => tickets->Map.get(id),
    list: async (~visibleTo, filter) =>
      tickets
      ->Map.values
      ->Array.fromIterator
      ->Array.filter(ticket => Ticket.canSee(ticket, visibleTo))
      ->Array.map(Ticket.summary)
      ->Array.filter(ticket => ticket->Ticket.matches(filter, ~by=visibleTo))
      ->Array.toSorted((a, b) => b.updatedAt -. a.updatedAt),
    update: async (id, rule) => {
      let decided = rule(tickets->Map.get(id))
      decided->Result.forEach(ticket => tickets->Map.set(id, ticket))
      decided
    },
  }
}

let migrations = [
  `CREATE TABLE tickets (
     id TEXT PRIMARY KEY,
     subject TEXT NOT NULL,
     customer_id TEXT NOT NULL,
     customer_name TEXT NOT NULL,
     assignee_id TEXT,
     assignee_name TEXT,
     status TEXT NOT NULL,
     updated_at REAL NOT NULL
   );
   CREATE TABLE messages (
     ticket_id TEXT NOT NULL REFERENCES tickets (id),
     position REAL NOT NULL,
     author_id TEXT NOT NULL,
     author_name TEXT NOT NULL,
     at REAL NOT NULL,
     text TEXT NOT NULL,
     PRIMARY KEY (ticket_id, position)
   )`,
  "ALTER TABLE tickets ADD COLUMN priority TEXT NOT NULL DEFAULT 'normal'",
]

let summaryOfRow = (row): Ticket.summary =>
  switch row {
  | dict{
      "id": JSON.String(id),
      "subject": JSON.String(subject),
      "customer_id": JSON.String(customerId),
      "customer_name": JSON.String(customerName),
      "assignee_id": assigneeId,
      "assignee_name": assigneeName,
      "status": JSON.String(status),
      "priority": JSON.String(priority),
      "updated_at": JSON.Number(updatedAt),
    } => {
      id,
      subject,
      customer: {id: customerId, name: customerName},
      assignee: switch (assigneeId, assigneeName) {
      | (String(id), String(name)) => Some({id, name})
      | _ => None
      },
      status: switch TicketCodec.status.decode(String(status)) {
      | Some(status) => status
      | None => JsError.throwWithMessage(`Ticket ${id} has the unknown status "${status}".`)
      },
      priority: switch TicketCodec.priority.decode(String(priority)) {
      | Some(priority) => priority
      | None => JsError.throwWithMessage(`Ticket ${id} has the unknown priority "${priority}".`)
      },
      updatedAt,
    }
  | _ => JsError.throwWithMessage("A row of `tickets` has a missing column or a wrong type.")
  }

let messageOfRow = (row): Ticket.message =>
  switch row {
  | dict{
      "author_id": JSON.String(id),
      "author_name": JSON.String(name),
      "at": JSON.Number(at),
      "text": JSON.String(text),
    } => {author: {id, name}, at, text}
  | _ => JsError.throwWithMessage("A row of `messages` has a missing column or a wrong type.")
  }

let sqlite = (db): t => {
  open LiveServer
  db->Sqlite.migrate(~context="ticketing", migrations)

  let read = (id): option<Ticket.t> =>
    db
    ->Sqlite.rows("SELECT * FROM tickets WHERE id = ?", [String(id)])
    ->Array.get(0)
    ->Option.map(row => {
      let {id, subject, customer, assignee, status, priority, updatedAt} = summaryOfRow(row)
      let messages =
        db
        ->Sqlite.rows("SELECT * FROM messages WHERE ticket_id = ? ORDER BY position", [String(id)])
        ->Array.map(messageOfRow)
      {Ticket.id, subject, customer, assignee, status, priority, updatedAt, messages}
    })

  let write = (ticket: Ticket.t) => {
    db->Sqlite.write(
      `INSERT INTO tickets (id, subject, customer_id, customer_name, assignee_id, assignee_name, status, priority, updated_at)
       VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?)
       ON CONFLICT (id) DO UPDATE SET
         assignee_id = excluded.assignee_id,
         assignee_name = excluded.assignee_name,
         status = excluded.status,
         priority = excluded.priority,
         updated_at = excluded.updated_at`,
      [
        String(ticket.id),
        String(ticket.subject),
        String(ticket.customer.id),
        String(ticket.customer.name),
        ticket.assignee->Option.mapOr(JSON.Null, person => String(person.id)),
        ticket.assignee->Option.mapOr(JSON.Null, person => String(person.name)),
        String(TicketCodec.statusName(ticket.status)),
        String(TicketCodec.priorityName(ticket.priority)),
        Number(ticket.updatedAt),
      ],
    )
    /* Messages are only ever added. */
    ticket.messages->Array.forEachWithIndex((message, position) =>
      db->Sqlite.write(
        "INSERT OR IGNORE INTO messages VALUES (?, ?, ?, ?, ?, ?)",
        [
          String(ticket.id),
          Number(Int.toFloat(position)),
          String(message.author.id),
          String(message.author.name),
          Number(message.at),
          String(message.text),
        ],
      )
    )
  }

  {
    find: async id => read(id),
    list: async (~visibleTo, filter) => {
      let customerId = switch visibleTo {
      | Agent(_) => JSON.Null
      | Customer({id}) => String(id)
      }
      let status =
        filter.status->Option.mapOr(JSON.Null, status => String(TicketCodec.statusName(status)))
      let priority =
        filter.priority->Option.mapOr(JSON.Null, priority => String(
          TicketCodec.priorityName(priority),
        ))
      /* `""` stands for nobody. */
      let assigneeId = switch filter.assignment {
      | None => JSON.Null
      | Some(Me) => String(Ticket.personOf(visibleTo).id)
      | Some(Unassigned) => String("")
      }
      db
      ->Sqlite.rows(
        `SELECT * FROM tickets
         WHERE (?1 IS NULL OR customer_id = ?1)
           AND (?2 IS NULL OR status = ?2)
           AND (?3 IS NULL OR ifnull(assignee_id, '') = ?3)
           AND (?4 IS NULL OR priority = ?4)
         ORDER BY updated_at DESC`,
        [customerId, status, assigneeId, priority],
      )
      ->Array.map(summaryOfRow)
      /* Not in SQL: SQLite ignores the case of the letters a to z only. */
      ->Array.filter(ticket => ticket->Ticket.includesText(filter.text))
    },
    update: async (id, rule) =>
      db->Sqlite.transaction(() => {
        let decided = rule(read(id))
        decided->Result.forEach(write)
        decided
      }),
  }
}
