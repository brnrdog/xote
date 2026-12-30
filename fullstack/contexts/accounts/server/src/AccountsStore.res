/* What Accounts needs from storage, and two ways to have it. */

type account = {user: Accounts.User.t, email: string, passwordHash: string}
type session = {tokenHash: string, userId: string, expiresAt: float}

type t = {
  addAccount: account => promise<unit>,
  accountByEmail: string => promise<option<account>>,
  /* Everyone who works here. */
  agents: unit => promise<array<Accounts.User.t>>,
  /* Also forgets the sessions that have expired. */
  addSession: (session, ~now: float) => promise<unit>,
  /* The user of a session that has not expired. */
  userOfSession: (string, ~now: float) => promise<option<Accounts.User.t>>,
  removeSession: string => promise<unit>,
}

let memory = (): t => {
  let accounts: Map.t<string, account> = Map.make()
  let sessions: Map.t<string, session> = Map.make()
  let all = () => accounts->Map.values->Array.fromIterator
  {
    addAccount: async account => accounts->Map.set(account.user.id, account),
    accountByEmail: async email => all()->Array.find(account => account.email == email),
    agents: async () =>
      all()->Array.map(account => account.user)->Array.filter(user => user.role == Agent),
    addSession: async (session, ~now) => {
      sessions->Map.forEach(({tokenHash, expiresAt}) =>
        if expiresAt <= now {
          sessions->Map.delete(tokenHash)->ignore
        }
      )
      sessions->Map.set(session.tokenHash, session)
    },
    userOfSession: async (tokenHash, ~now) =>
      switch sessions->Map.get(tokenHash) {
      | Some({userId, expiresAt}) if expiresAt > now =>
        accounts->Map.get(userId)->Option.map(account => account.user)
      | _ => None
      },
    removeSession: async tokenHash => sessions->Map.delete(tokenHash)->ignore,
  }
}

let migrations = [
  `CREATE TABLE accounts (
     id TEXT PRIMARY KEY,
     name TEXT NOT NULL,
     role TEXT NOT NULL,
     email TEXT NOT NULL UNIQUE,
     password_hash TEXT NOT NULL
   );
   CREATE TABLE sessions (
     token_hash TEXT PRIMARY KEY,
     user_id TEXT NOT NULL REFERENCES accounts (id),
     expires_at REAL NOT NULL
   )`,
]

let userOfRow = (row): Accounts.User.t =>
  switch row {
  | dict{"id": JSON.String(id), "name": JSON.String(name), "role": JSON.String(role)} =>
    switch Accounts.UserCodec.role.decode(String(role)) {
    | Some(role) => {id, name, role}
    | None => JsError.throwWithMessage(`Account ${id} has the unknown role "${role}".`)
    }
  | _ => JsError.throwWithMessage("A row of `accounts` lacks id, name or role.")
  }

let accountOfRow = row =>
  switch row {
  | dict{"email": JSON.String(email), "password_hash": JSON.String(passwordHash)} => {
      user: userOfRow(row),
      email,
      passwordHash,
    }
  | _ => JsError.throwWithMessage("A row of `accounts` lacks email or password_hash.")
  }

let sqlite = (db): t => {
  open KitServer
  db->Sqlite.migrate(~context="accounts", migrations)
  {
    addAccount: async ({user, email, passwordHash}) =>
      db->Sqlite.write(
        "INSERT INTO accounts (id, name, role, email, password_hash) VALUES (?, ?, ?, ?, ?)",
        [
          String(user.id),
          String(user.name),
          String(Accounts.User.roleName(user.role)),
          String(email),
          String(passwordHash),
        ],
      ),
    accountByEmail: async email =>
      db->Sqlite.rows("SELECT * FROM accounts WHERE email = ?", [String(email)])
      ->Array.get(0)
      ->Option.map(accountOfRow),
    agents: async () =>
      db->Sqlite.rows("SELECT * FROM accounts WHERE role = 'agent' ORDER BY name", [])
      ->Array.map(userOfRow),
    addSession: async ({tokenHash, userId, expiresAt}, ~now) => {
      db->Sqlite.write("DELETE FROM sessions WHERE expires_at <= ?", [Number(now)])
      db->Sqlite.write(
        "INSERT INTO sessions VALUES (?, ?, ?)",
        [String(tokenHash), String(userId), Number(expiresAt)],
      )
    },
    userOfSession: async (tokenHash, ~now) =>
      db->Sqlite.rows(
        `SELECT accounts.* FROM accounts JOIN sessions ON sessions.user_id = accounts.id
         WHERE sessions.token_hash = ? AND sessions.expires_at > ?`,
        [String(tokenHash), Number(now)],
      )
      ->Array.get(0)
      ->Option.map(userOfRow),
    removeSession: async tokenHash =>
      db->Sqlite.write("DELETE FROM sessions WHERE token_hash = ?", [String(tokenHash)]),
  }
}
