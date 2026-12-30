/***
Runs a `Request => promise<Response>` function on Node's `http` server. This is
the only module of the kit that depends on it.
*/

/** Listens, and stops the process if it cannot. A body over `maxBytes` is
    refused with a 413. Port 0 picks a free one. */
let serve: (
  Web.Request.t => promise<Web.Response.t>,
  ~port: int,
  ~host: string,
  ~maxBytes: int,
  ~onListening: int => unit,
) => unit
