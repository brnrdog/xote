/***
Bindings to the web-standard types a server is made of, and the few helpers a
route needs. Everything here works in any runtime with `Request` and `Response`.
*/

module Headers = {
  type t
  @send external get: (t, string) => Null.t<string> = "get"
  let get = (headers, name) => headers->get(name)->Null.toOption
}

module Request = {
  type t = {url: string, method: string, headers: Headers.t}
  @send external text: t => promise<string> = "text"
}

module Url = {
  type t = {pathname: string, search: string, host: string, hostname: string}
  type params
  @new external make: string => t = "URL"
  @get external params: t => params = "searchParams"
  @send external get: (params, string) => Null.t<string> = "get"
  let param = (url, name) => url->params->get(name)->Null.toOption
}

module Stream = {
  type t
  type controller
  type source = {pull: controller => promise<unit>, cancel: unit => unit}
  type strategy = {highWaterMark: int}
  @new external make: (source, strategy) => t = "ReadableStream"
  @send external enqueue: (controller, Uint8Array.t) => unit = "enqueue"
  @send external close: controller => unit = "close"
}

module Response = {
  type t = {status: int, headers: Headers.t}
  type options = {status: int, headers: dict<string>}
  @new @scope("globalThis") external make: (string, options) => t = "Response"
  @new @scope("globalThis") external stream: (Stream.t, options) => t = "Response"
}

type encoder
@new external encoder: unit => encoder = "TextEncoder"
@send external encode: (encoder, string) => Uint8Array.t = "encode"
/** Text as UTF-8. */
let bytes = {
  let encoder = encoder()
  text => encoder->encode(text)
}

let url = (request: Request.t) => Url.make(request.url)

let contentType = (request: Request.t) =>
  request.headers->Headers.get("content-type")->Option.getOr("")

let text = (~status, body) =>
  Response.make(
    body,
    {
      status,
      headers: dict{
        "content-type": "text/plain; charset=utf-8",
        "x-content-type-options": "nosniff",
      },
    },
  )

/** Status 303, so the browser follows with a `GET`. */
let redirect = (~headers=dict{}, target) =>
  Response.make("", {status: 303, headers: Dict.assign(dict{"location": target}, headers)})

/** Whether a page of this site sent the request. `Server` checks it before any
    change. A browser sends `Origin` with every POST. Only the host is compared,
    since the server may be behind a proxy that ends TLS. */
let isSameOrigin = (request: Request.t) =>
  switch request.headers->Headers.get("origin") {
  | None => false
  | Some(origin) =>
    switch Url.make(origin) {
    | {host} => host == url(request).host
    | exception _ => false
    }
  }

let cookie = (request: Request.t, name) =>
  request.headers
  ->Headers.get("cookie")
  ->Option.getOr("")
  ->String.split(";")
  ->Array.findMap(part => {
    let part = part->String.trim
    part->String.startsWith(name ++ "=")
      ? Some(part->String.slice(~start=String.length(name) + 1))
      : None
  })

/** For the log, when `isSameOrigin` says no. */
let originMismatch = (request: Request.t) => {
  let origin = request.headers->Headers.get("origin")->Option.getOr("nowhere")
  let shown = JSON.stringify(String(origin->String.slice(~start=0, ~end=300)))
  `It came from ${shown}, and was sent to the host "${url(request).host}". If that is a page of this site, a proxy in front of the server does not pass on the \`Host\` header.`
}

/** The fields of a form that was posted. One that is not there is `""`. */
let formFields = async request => {
  /* A form's body reads like the query of a URL. */
  let form = Url.make("http://here/?" ++ (await Request.text(request)))
  name => form->Url.param(name)->Option.getOr("")
}

/** For an address that came from outside: itself if it is a path of this site,
    and `/` if not. */
let ownPath = address =>
  switch Url.make("http://here" ++ address) {
  | {host: "here", pathname, search}
    if address->String.startsWith("/") && !(pathname->String.startsWith("//")) =>
    pathname ++ search
  | _ => "/"
  | exception _ => "/"
  }
