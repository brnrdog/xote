/***
The browser's side of the kit: opens screens, keeps them up to date and sends
commands. The whole of an app's browser entry is

```rescript
Kit.Client.start(App.app, ~rootId="root")
```
*/

/** Takes over the page the server rendered into the element `rootId`. */
let start: (App.t, ~rootId: string) => unit

/* What follows is for tests. `start` is `make` with a real browser, and then
   hydration. */

type t
let make: (App.t, ~browser: Browser.t, ~location: Signal.t<Router.location>, Wire.page) => t
let shown: t => Signal.t<App.shown>
let status: t => Signal.t<Connection.status>
