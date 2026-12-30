module Source = {
  type t
  type message = {data: string}

  @new external make: string => t = "EventSource"
  @send external on: (t, string, message => unit) => unit = "addEventListener"
  @set external onError: (t, unit => unit) => unit = "onerror"
  @send external close: t => unit = "close"
  @get external readyState: t => int = "readyState"
  let closed = 2
}

@val external setTimeout: (unit => unit, int) => unit = "setTimeout"
@val @scope("location") external reload: unit => unit = "reload"
@val @scope("location") external assign: string => unit = "assign"
@val @scope("document") external hidden: bool = "hidden"
@val @scope("document") external onDocument: (string, unit => unit) => unit = "addEventListener"

let setTitle: string => unit = %raw(`function (title) { document.title = title }`)

let textOf: string => option<string> = %raw(`function (id) {
  return document.getElementById(id)?.textContent ?? undefined
}`)

let focusFirstChild: string => unit = %raw(`function (id) {
  document.getElementById(id)?.firstElementChild?.focus({ preventScroll: true })
}`)

/* The body of the response, or a rejection when there is no usable one. */
let post: (string, string) => promise<string> = %raw(`async function (url, body) {
  const response = await fetch(url, {
    method: "POST",
    headers: { "content-type": "application/json" },
    body,
    signal: AbortSignal.timeout(20000),
  })
  return response.text()
}`)
