# The kit: xote-fullstack

Two private packages, not published. They know nothing about the app beside them, and the boundary check fails if one of its names turns up here.

`shared` (`xote-fullstack`, `Kit`) runs on both sides:

| Module | For |
| --- | --- |
| `Codec`, `Query`, `Commands` | Declaring what travels |
| `Needs`, `Screen`, `App` | Declaring what is shown, and where |
| `Page`, `Action`, `Outcome` | Inside a view: data, sending, and saying why it did not work |
| `Denied`, `Location`, `Connection` | Types an app meets on the way |
| `Client` | The browser's `main` calls `Client.start(app, ~rootId)` |
| `Wire`, `Answers`, `Reuse`, `Browser` | Inside |

`server` (`xote-fullstack-server`, `KitServer`) runs on Node:

| Module | For |
| --- | --- |
| `Server` | `Server.make(config)` is a `Request => promise<Response>`. `Server.answer` and `Server.handler` make what it takes |
| `Web` | Bindings to `Request`, `Response` and streams, and a few helpers for routes |
| `NodeHttp` | Serves such a function on `node:http`. The only module that needs it |
| `Sqlite` | `node:sqlite`, with migrations and transactions |
| `Live` | Inside: the revision, and the streams waiting for the next one |

`testing` binds `node:test`, for tests only.

It depends on Xote and on Node, and on nothing else. The kit takes three addresses: every page that no route of the app answers, `GET /_live` and `POST /_command`. `Wire.res` describes what they say.
