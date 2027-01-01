/* What `Client` does to the browser, as a record, so that tests can pass one of
   their own. */

type listeners = {
  answers: string => unit,
  stale: string => unit,
  /* `isOver`: the browser has given up, as it does after a response that is not
     a 200, for instance from a proxy during a deploy. */
  lost: (~isOver: bool) => unit,
}

type t = {
  /* Opens a stream of server-sent events. The result closes it. */
  listen: (string, listeners) => unit => unit,
  /* The body of the response, or a rejection when there is none. */
  post: (string, string) => promise<string>,
  after: (~seconds: int, unit => unit) => unit,
  isHidden: unit => bool,
  onVisibilityChange: (unit => unit) => unit,
  /* Another page is about to replace this one, as after a form is sent. */
  onLeaving: (unit => unit) => unit,
  setTitle: string => unit,
  assign: string => unit,
  reload: unit => unit,
}

let real: t = {
  listen: %raw(`function (url, { answers, stale, lost }) {
    const source = new EventSource(url)
    source.addEventListener("answers", (event) => answers(event.data))
    source.addEventListener("stale", (event) => stale(event.data))
    source.onerror = () => lost(source.readyState === EventSource.CLOSED)
    return () => source.close()
  }`),
  post: %raw(`async function (url, body) {
    const response = await fetch(url, {
      method: "POST",
      headers: { "content-type": "application/json" },
      body,
      signal: AbortSignal.timeout(20000),
    })
    return response.text()
  }`),
  after: %raw(`function (seconds, fn) { setTimeout(fn, seconds * 1000) }`),
  isHidden: %raw(`function () { return document.hidden }`),
  onVisibilityChange: %raw(`function (fn) { document.addEventListener("visibilitychange", fn) }`),
  onLeaving: %raw(`function (fn) { window.addEventListener("beforeunload", fn) }`),
  setTitle: %raw(`function (title) { document.title = title }`),
  assign: %raw(`function (url) { location.assign(url) }`),
  reload: %raw(`function () { location.reload() }`),
}

let textOf: string => option<string> = %raw(`function (id) {
  return document.getElementById(id)?.textContent ?? undefined
}`)

let focusFirstChild: string => unit = %raw(`function (id) {
  document.getElementById(id)?.firstElementChild?.focus({ preventScroll: true })
}`)
