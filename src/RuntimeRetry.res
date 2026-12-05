/* What fetches again after a failure: how an error boundary's retry reaches
   the async values whose failure it caught.

   `Async.make` records, for each failure a fetch ends in, how to fetch that
   value again. A failure keeps its identity on its way to a boundary — a
   computed that reads a failed value holds and rethrows the same one — so the
   boundary looks up what it caught. ReScript wraps a JavaScript error in a
   fresh `JsExn` each time it is caught, so the key is the error inside.
   Failures that are not objects (a thrown string) cannot be keys; a retry
   renders afresh without fetching them again. */

let retries: WeakMap.t<Obj.t, array<unit => unit>> = WeakMap.make()

let isObject: Obj.t => bool = %raw(`function (v) {
  return v !== null && (typeof v === "object" || typeof v === "function")
}`)

/* The value a failure stands for, whether caught (`JsExn`-wrapped) or not. */
let unwrap: Obj.t => Obj.t = %raw(`function (v) {
  return v != null && v.RE_EXN_ID === "JsExn" ? v._1 : v
}`)

let key = (failure: Obj.t): option<Obj.t> => {
  let value = unwrap(failure)
  isObject(value) ? Some(value) : None
}

/* Remember that `failure` came from a fetch `again` starts afresh. */
let record = (failure: Obj.t, again: unit => unit): unit =>
  switch key(failure) {
  | Some(k) =>
    switch retries->WeakMap.get(k) {
    | Some(agains) => agains->Array.push(again)->ignore
    | None => retries->WeakMap.set(k, [again])->ignore
    }
  | None => ()
  }

/* Fetch again every value that ended in `failure`. Each is fetched once: a
   new failure is recorded afresh. */
let retry = (failure: exn): unit =>
  switch key(Obj.magic(failure)) {
  | Some(k) =>
    switch retries->WeakMap.get(k) {
    | Some(agains) => {
        retries->WeakMap.delete(k)->ignore
        agains->Array.forEach(again => again())
      }
    | None => ()
    }
  | None => ()
  }
