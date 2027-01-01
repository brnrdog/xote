# Xote Fullstack: the kit

Two private packages, not published. They know nothing about the apps in `examples/`, and the boundary check fails if the name of one turns up here.

`shared` (`xote-fullstack`, `Kit`) runs on both sides:

| Module | For |
| --- | --- |
| `Codec`, `Query`, `Commands` | Declaring what travels |
| `Needs`, `Screen`, `App` | Declaring what is shown, and where |
| `Page`, `Action`, `Outcome` | Inside a view: data, sending, and saying why it did not work |
| `Form` | The parts of a form that sends a command: `Field`, `Input`, `Choice`, `Button` |
| `Denied`, `Location`, `Connection` | Types an app meets on the way |
| `Client` | The browser's `main` calls `Client.start(app)` |
| `Wire`, `Answers`, `Reuse`, `Shape`, `Browser` | Inside |

`server` (`xote-fullstack-server`, `KitServer`) runs on Node:

| Module | For |
| --- | --- |
| `Server` | `Server.start(config)` is a whole server, and `Server.make(config)` the same as a `Request => promise<Response>`. `Server.context`, with `answer`, `publicAnswer`, `commands` and `publicPost`, says what a part of the app does |
| `Session` | Who is asking: `make` with a cookie and a store, `none` without sign-in |
| `Password` | Hashing a password, and comparing one |
| `Web` | Bindings to `Request`, `Response` and streams, and a few helpers for routes |
| `NodeHttp` | Serves such a function on `node:http`. The only module that needs it |
| `Sqlite` | `node:sqlite`, with migrations and transactions |
| `Live`, `Document`, `Assets`, `Hash` | Inside: the streams that wait for a change, the HTML around a page, the built files |

`server/vite.mjs` exports `clientBundle`, the Vite configuration that builds what `assets` names.

`testing` binds `node:test`, for tests only.

It depends on Xote and on Node, and on nothing else. The kit takes three addresses: `/assets/`, `GET /_live` and `POST /_command`. Every other `GET` is a page, and every other `POST` a `Server.publicPost` of a context. `Wire.res` describes what they say.
