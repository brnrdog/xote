/* Async values: computeds over promises.

   A deliberate re-export of `rescript-signals` (see `Signal.res` for why), with
   two additions. During a server render no fetch starts, as for `Resource`:
   the value is simply not ready there, so the server renders what does not
   need it, and the client fetches once it hydrates. And a value that fails can
   be fetched again by the error boundary that caught its failure: the fetch
   reads a private `attempt` counter, and each failure is recorded with the
   way to bump it (see `RuntimeRetry`). */

exception NotReady = Signals.Async.NotReady

@send external onRejected: (promise<'a>, Obj.t => unit) => promise<unit> = "catch"

let make = (fetch: unit => promise<'a>, ~name: option<string>=?): Signal.t<'a> =>
  if RuntimeLifecycle.serverRendering() {
    Obj.magic(Signals.Computed.make(() => throw(NotReady), ~name?))
  } else {
    let attempt = Signal.make(0)
    let again = () => Signal.update(attempt, n => n + 1)
    Obj.magic(
      Signals.Async.make(() => {
        let _ = Signal.get(attempt)
        switch fetch() {
        | promise => {
            /* A side branch: the value still settles from `promise` itself. */
            promise->onRejected(failure => RuntimeRetry.record(failure, again))->ignore
            promise
          }
        | exception exn => {
            RuntimeRetry.record(Obj.magic(exn), again)
            throw(exn)
          }
        }
      }, ~name?),
    )
  }

let isPending = Signals.Async.isPending

let mutate = (value: Signal.t<'a>, next: 'a): unit => Signals.Async.mutate(Obj.magic(value), next)
