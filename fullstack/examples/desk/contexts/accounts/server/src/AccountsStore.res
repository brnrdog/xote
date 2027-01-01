/* What Accounts needs from storage, and two ways to have it. */

type account = {user: Accounts.User.t, email: string, passwordHash: string}

type t = {
  addAccount: account => promise<unit>,
  user: string => promise<option<Accounts.User.t>>,
  accountByEmail: string => promise<option<account>>,
  /* Everyone who works here. */
  agents: unit => promise<array<Accounts.User.t>>,
}

let memory = (): t => {
  let accounts: Map.t<string, account> = Map.make()
  let all = () => accounts->Map.values->Array.fromIterator
  {
    addAccount: async account => accounts->Map.set(account.user.id, account),
    user: async id => accounts->Map.get(id)->Option.map(account => account.user),
    accountByEmail: async email => all()->Array.find(account => account.email == email),
    agents: async () =>
      all()->Array.map(account => account.user)->Array.filter(user => user.role == Agent),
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
  /* Xote Live keeps the sessions now. */
  `DROP TABLE sessions`,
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
  open LiveServer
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
    user: async id =>
      db
      ->Sqlite.rows("SELECT * FROM accounts WHERE id = ?", [String(id)])
      ->Array.get(0)
      ->Option.map(userOfRow),
    accountByEmail: async email =>
      db
      ->Sqlite.rows("SELECT * FROM accounts WHERE email = ?", [String(email)])
      ->Array.get(0)
      ->Option.map(accountOfRow),
    agents: async () =>
      db
      ->Sqlite.rows("SELECT * FROM accounts WHERE role = 'agent' ORDER BY name", [])
      ->Array.map(userOfRow),
  }
}
