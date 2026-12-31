/***
SQL on Node's built-in SQLite, for contexts to write storage adapters with.
Values go in and come out as JSON values: strings, numbers and null.
*/
type t

/** Opens the file, or creates it and its directory. `":memory:"` is a database that is not kept. */
let open_: string => t

/**
Runs the steps this database has not had yet, in order. A context owns its
tables and its list of steps. Only ever add to the end of a list: a database
remembers how many steps it has had, not which.
*/
let migrate: (t, ~context: string, array<string>) => unit

let rows: (t, string, array<JSON.t>) => array<dict<JSON.t>>
/** Throws for a text with a NUL character, which SQLite would cut there. */
let write: (t, string, array<JSON.t>) => unit

/** Everything `fn` writes, or nothing if it throws. `fn` cannot wait. */
let transaction: (t, unit => 'a) => 'a
