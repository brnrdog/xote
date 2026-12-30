/* The server's `main`: reads the environment, picks the storage and listens. */

open KitServer

@val @scope("process") external env: dict<string> = "env"
@val @scope(("import", "meta")) external dirname: string = "dirname"
@module("node:fs") external mkdirSync: (string, {"recursive": bool}) => unit = "mkdirSync"
@module("node:path") external directoryOf: string => string = "dirname"
@module("node:path") external resolve: (string, string) => string = "resolve"

let port = env->Dict.get("PORT")->Option.flatMap(text => Int.fromString(text))->Option.getOr(3000)
let host = env->Dict.get("HOST")->Option.getOr("127.0.0.1")
let databaseFile =
  env->Dict.get("DATABASE")->Option.getOr(resolve(dirname, "../../../data/desk.sqlite"))

let log = (~reference, details) => Console.error(`[${reference}] ${details}`)

mkdirSync(directoryOf(databaseFile), {"recursive": true})
let db = Sqlite.open_(databaseFile)
let accountsStore = AccountsServer.AccountsStore.sqlite(db)
let ticketStore = TicketingServer.TicketStore.sqlite(db)
await Seed.fill(~accountsStore, ~ticketStore)

Wiring.make(
  ~accountsStore,
  ~ticketStore,
  ~assets=Assets.load(env->Dict.get("ASSETS")->Option.getOr(resolve(dirname, "../../ui/dist"))),
  ~secureCookies=env->Dict.get("SECURE_COOKIES") == Some("1"),
  ~log,
)->NodeHttp.serve(~port, ~host, ~maxBytes=1_000_000, ~onListening=port => {
  Console.log(`Support desk on http://${host}:${Int.toString(port)} (data in ${databaseFile})`)
  Console.log(`Sign in with the password "${Seed.password}" as:`)
  Seed.people->Array.forEach((({role}, email)) =>
    Console.log(`  ${email}  ${Accounts.User.roleName(role)}`)
  )
})
