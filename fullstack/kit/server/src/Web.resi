/***
Bindings to the web-standard types a server is made of, and the few helpers a
route needs. Everything here works in any runtime with `Request` and `Response`.
*/

module Headers: {
  type t
  let get: (t, string) => option<string>
}

module Request: {
  type t = {url: string, method: string, headers: Headers.t}
  let text: t => promise<string>
}

module Url: {
  type t = {pathname: string, search: string, host: string}
  let make: string => t
  let param: (t, string) => option<string>
}

module Stream: {
  type t
  type controller
  type source = {pull: controller => promise<unit>, cancel: unit => unit}
  type strategy = {highWaterMark: int}
  @new external make: (source, strategy) => t = "ReadableStream"
  @send external enqueue: (controller, Uint8Array.t) => unit = "enqueue"
  @send external close: controller => unit = "close"
}

module Response: {
  type t = {status: int, headers: Headers.t}
  type options = {status: int, headers: dict<string>}
  @new @scope("globalThis") external make: (string, options) => t = "Response"
  @new @scope("globalThis") external stream: (Stream.t, options) => t = "Response"
}

/** Text as UTF-8. */
let bytes: string => Uint8Array.t

let url: Request.t => Url.t
let text: (~status: int, string) => Response.t

/** Status 303, so the browser follows with a `GET`. */
let redirect: (~headers: dict<string>=?, string) => Response.t

/** Whether a page of this site sent the request. Check it before any change. */
let isSameOrigin: Request.t => bool
let cookie: (Request.t, string) => option<string>
