/* Asynchronous values as signals.

   A resource is a `Signal.t<state<'a>>` view of an async value
   (rescript-signals' `Async`): the async value runs the fetch, so the signals
   it reads before its first `await` are its dependencies and a change to any
   of them fetches again, and only the latest fetch settles it. The view reads
   its value as `Ready`, or `Refreshing` while a later fetch is in flight, its
   `NotReady` as `Pending` and its failure as `Failed`. An effect per resource
   keeps the async value attached, so it fetches again as soon as a dependency
   changes whether or not anything reads it, and drives the suspense.

   A resource created under a `View.Suspense` holds that suspense until its
   first fetch settles, through `RuntimeLifecycle.suspend`. Later fetches never
   suspend again: they show as `Refreshing` with the previous value kept. Every
   fetch, first or later, counts toward that suspense's `inFlight` while it is
   in flight, which is what `View.Suspense.pending` reads.

   `hold` lets a component make its own suspense wait for a resource created
   somewhere else, with the same rule: until the resource first has a value or
   fails. */

type state<'a> =
  | Pending
  | Ready('a)
  | Refreshing('a)
  | Failed(exn)

type t<'a> = Signal.t<state<'a>>

let value = (state: state<'a>): option<'a> =>
  switch state {
  | Ready(value) | Refreshing(value) => Some(value)
  | Pending | Failed(_) => None
  }

let isLoading = (state: state<'a>): bool =>
  switch state {
  | Pending | Refreshing(_) => true
  | Ready(_) | Failed(_) => false
  }

/* What `refetch` and `mutate` reach a resource's fetch through, keyed by its
   signal. */
type controller = {
  /* The async value the resource is a view of (rescript-signals' `Async`):
     it runs the fetch, keeps only the latest one, and holds the value or the
     failure. */
  async: Obj.t,
  /* Read by the fetch, so bumping it fetches again with the same
     dependencies. */
  trigger: Signal.t<int>,
  /* Ends the wait of the suspense the resource was created under. */
  resume: unit => unit,
  /* This resource's share of that suspense's fetches in flight. */
  flight: RuntimeLifecycle.flight,
}

let controllers: WeakMap.t<Obj.t, controller> = WeakMap.make()

/* A resource without a fetch of its own, and what `refetch` and `mutate` on it
   reach instead: a `chain` stands for the resource that runs its fetch, a
   derived resource (`map`, `all`, ...) for the resources it derives from. */
type link =
  | Own(Obj.t)
  | Sources(array<Obj.t>)

let links: WeakMap.t<Obj.t, link> = WeakMap.make()

/* The state of an async value: its value, `Refreshing` while a later fetch is
   in flight; `Pending` while it has none yet; `Failed` with what its fetch
   threw. Tracked like any read. */
let stateOf = (value: Signal.t<'a>): state<'a> =>
  switch Signal.get(value) {
  | current =>
    Signals.Async.isPending(() => Signal.get(value)) ? Refreshing(current) : Ready(current)
  | exception Signals.Async.NotReady => Pending
  | exception exn => Failed(exn)
  }

/* The machinery behind `make` and `chain`: an async value running `fetch`
   (whose reads before its first `await` are its dependencies, like any async
   value's), seen through `stateOf`. `fetch` is handed how many times
   `refetch` has asked for a new fetch. A resource that `suspends` makes the
   nearest suspense wait for its first value or failure and counts its fetches
   toward it; one that does not leaves both to whoever wraps it. */
let makeAsync = (~suspends: bool, fetch: int => promise<'a>): t<'a> =>
  /* On the server nothing awaits the fetch, so none is started. */
  if RuntimeLifecycle.serverRendering() {
    Signal.make(Pending)
  } else {
    let trigger = Signal.make(0)
    let value: Signal.t<'a> = Obj.magic(
      Signals.Async.make(() => fetch(Signal.get(trigger))),
    )
    /* While the resource is alive it shows the async value's state. Once the
       component that created it is released it keeps the state it had: a
       fetch in flight is dropped when it lands, and since nothing reads the
       async value any more it fetches nothing again. */
    let alive = Signal.make(true)
    let final = ref(Pending)
    let state = Computed.make(() => Signal.get(alive) ? stateOf(value) : final.contents)
    let controller = {
      async: Obj.magic(value),
      trigger,
      resume: suspends ? RuntimeLifecycle.suspend() : () => (),
      flight: suspends ? RuntimeLifecycle.flight() : RuntimeLifecycle.noFlight,
    }
    controllers->WeakMap.set(Obj.magic(state), controller)->ignore
    /* Released with the component that created it: a suspense still waiting
       for it stops waiting. */
    RuntimeOwner.track(RuntimeOwner.addDisposer, () => {
      final := Signal.peek(state)
      Signal.set(alive, false)
      controller.resume()
      controller.flight.finish()
    })
    /* Keeps the async value attached, so a dependency change fetches again at
       once whether or not anything else reads the resource, and follows its
       state for the suspense: the wait ends when it first leaves `Pending`,
       and the fetches in flight are counted while it is loading. Released
       with the component, like the resource. */
    Effect.run(() => {
      let state = Signal.get(state)
      switch state {
      | Pending => ()
      | Ready(_) | Refreshing(_) | Failed(_) => controller.resume()
      }
      if isLoading(state) {
        controller.flight.start()
      } else {
        controller.flight.finish()
      }
      None
    })
    state
  }

let make = (fetch: unit => promise<'a>): t<'a> => makeAsync(~suspends=true, _ => fetch())

/* Make the suspense of the calling component wait for a resource created
   elsewhere. The wait follows the creator's rule: it lasts until the resource
   first leaves `Pending` — a value or a failure — and never comes back, so a
   resource that already has one holds nothing. Its fetches count toward the
   suspense's `inFlight` for as long as the hold lasts. Released with the
   calling component. */
let hold = (resource: t<'a>): unit =>
  if !RuntimeLifecycle.serverRendering() {
    switch RuntimeLifecycle.nearestSuspense() {
    | None => ()
    | Some(suspense) => {
        let flight = RuntimeLifecycle.flightOn(suspense)
        /* `None` before the first run; then the open wait, if any. Once the
           resource has left `Pending` it is `Some(noop)` for good. */
        let wait: ref<option<unit => unit>> = ref(None)
        let endWait = () =>
          switch wait.contents {
          | Some(resume) => {
              wait := Some(() => ())
              resume()
            }
          | None => wait := Some(() => ())
          }
        RuntimeOwner.track(RuntimeOwner.addDisposer, () => {
          endWait()
          flight.finish()
        })
        Effect.run(() => {
          let state = Signal.get(resource)
          switch (state, wait.contents) {
          | (Pending, None) => wait := Some(RuntimeLifecycle.suspendOn(suspense))
          | (Pending, Some(_)) => ()
          | (Ready(_) | Refreshing(_) | Failed(_), _) => endWait()
          }
          if isLoading(state) {
            flight.start()
          } else {
            flight.finish()
          }
          None
        })
      }
    }
  }

/* Two states are the same when they are the same case carrying the same
   value. A derived resource builds a new state on every recompute, so this
   is its cutoff: readers wake only when the case or the value changed. */
let sameState = (a: state<'a>, b: state<'a>): bool =>
  switch (a, b) {
  | (Pending, Pending) => true
  | (Ready(x), Ready(y)) | (Refreshing(x), Refreshing(y)) => x === y
  | (Failed(x), Failed(y)) => x === y
  | _ => false
  }

/* A resource derived from `sources`. Its state is:
   - `Failed` as soon as one source has failed (the first, in order);
   - else `Pending` while one source has no value yet;
   - else `derive` of every source's value, `Refreshing` while one source is
     fetching again and `Ready` otherwise.
   `derive` is not run again while every source still carries the same value,
   so a source that only starts or stops refreshing keeps the derived value as
   it was. A `derive` that throws makes the derived resource `Failed`. */
let derived = (sources: array<t<Obj.t>>, derive: array<Obj.t> => 'b): t<'b> => {
  let last: ref<option<(array<Obj.t>, 'b)>> = ref(None)
  let resource = Computed.make(() => {
    let states = sources->Array.map(Signal.get)
    let failure = states->Array.findMap(state =>
      switch state {
      | Failed(exn) => Some(exn)
      | Pending | Ready(_) | Refreshing(_) => None
      }
    )
    switch failure {
    | Some(exn) => Failed(exn)
    | None =>
      if states->Array.some(state =>
        switch state {
        | Pending => true
        | Ready(_) | Refreshing(_) | Failed(_) => false
        }
      ) {
        Pending
      } else {
        let values = states->Array.filterMap(value)
        let refreshing = states->Array.some(isLoading)
        let reused = switch last.contents {
        | Some((inputs, output)) if inputs->Array.everyWithIndex((input, index) =>
            input === values->Array.getUnsafe(index)
          ) =>
          Some(output)
        | _ => None
        }
        switch reused {
        | Some(output) => refreshing ? Refreshing(output) : Ready(output)
        | None =>
          switch derive(values) {
          | output => {
              last := Some((values, output))
              refreshing ? Refreshing(output) : Ready(output)
            }
          | exception exn => Failed(exn)
          }
        }
      }
    }
  }, ~equals=sameState)
  links->WeakMap.set(Obj.magic(resource), Sources(Obj.magic(sources)))->ignore
  resource
}

let map = (resource: t<'a>, fn: 'a => 'b): t<'b> =>
  derived([Obj.magic(resource)], values => fn(Obj.magic(values->Array.getUnsafe(0))))

let map2 = (first: t<'a>, second: t<'b>, fn: ('a, 'b) => 'c): t<'c> =>
  derived([Obj.magic(first), Obj.magic(second)], values =>
    fn(Obj.magic(values->Array.getUnsafe(0)), Obj.magic(values->Array.getUnsafe(1)))
  )

let map3 = (first: t<'a>, second: t<'b>, third: t<'c>, fn: ('a, 'b, 'c) => 'd): t<'d> =>
  derived([Obj.magic(first), Obj.magic(second), Obj.magic(third)], values =>
    fn(
      Obj.magic(values->Array.getUnsafe(0)),
      Obj.magic(values->Array.getUnsafe(1)),
      Obj.magic(values->Array.getUnsafe(2)),
    )
  )

let all = (resources: array<t<'a>>): t<array<'a>> =>
  derived(Obj.magic(resources), values => Obj.magic(values))

/* A resource whose fetch needs the value of another. The fetch runs when the
   source settles with a value (`Ready`), never while it has none or is only
   refreshing, so a slow source does not start a fetch per state change. Seen
   from outside, the chain is loading while either fetch is: `Pending` or
   `Failed` while the source is, and the chain's own state otherwise, shown as
   `Refreshing` while the source refreshes. Like `make`, it makes the
   suspense it is created under wait — here until it first has a value or
   fails, which takes the source too. */
let chain = (source: t<'a>, fetch: 'a => promise<'b>): t<'b> => {
  /* The source's value, which changes only when the value does: a source
     that starts or stops refreshing changes nothing here, so it fetches
     nothing. While the source has no value, reading this throws what it has
     instead — `NotReady` or its failure — and the chain's own async value
     holds that rather than fetching. */
  let sourceValue = Computed.make(() =>
    switch Signal.get(source) {
    | Ready(value) | Refreshing(value) => value
    | Pending => throw(Signals.Async.NotReady)
    | Failed(exn) => throw(exn)
    }
  , ~equals=(a, b) => a === b)
  let own = makeAsync(~suspends=false, _ => fetch(Signal.get(sourceValue)))
  let resource = Computed.make(() =>
    switch (Signal.get(source), Signal.get(own)) {
    | (Pending, _) => Pending
    | (Failed(exn), _) => Failed(exn)
    | (Refreshing(_), Ready(value)) => Refreshing(value)
    | (Ready(_) | Refreshing(_), state) => state
    }
  , ~equals=sameState)
  links->WeakMap.set(Obj.magic(resource), Own(Obj.magic(own)))->ignore
  hold(resource)
  resource
}

/* The fetches `resource` stands for, each once however many paths lead to
   it: its own, or those of what it derives from. */
let rec collectTriggers = (resource: Obj.t, seen: Set.t<Obj.t>, triggers: array<Signal.t<int>>) =>
  if !(seen->Set.has(resource)) {
    seen->Set.add(resource)
    switch controllers->WeakMap.get(resource) {
    | Some(controller) => triggers->Array.push(controller.trigger)
    | None =>
      switch links->WeakMap.get(resource) {
      | Some(Own(own)) => collectTriggers(own, seen, triggers)
      | Some(Sources(sources)) => sources->Array.forEach(source => collectTriggers(source, seen, triggers))
      | None => ()
      }
    }
  }

let refetch = (resource: t<'a>): unit => {
  let triggers = []
  collectTriggers(Obj.magic(resource), Set.make(), triggers)
  /* One batch: a resource two of them lead to fetches once. */
  Signal.batch(() => triggers->Array.forEach(trigger => Signal.update(trigger, count => count + 1)))
}

let rec mutate = (resource: t<'a>, value: 'a): unit =>
  switch controllers->WeakMap.get(Obj.magic(resource)) {
  /* The async value drops the fetch in flight and settles with `value`; the
     resource's own effect then ends the suspense's wait and its count. */
  | Some(controller) => Signals.Async.mutate(Obj.magic(controller.async), value)
  | None =>
    switch links->WeakMap.get(Obj.magic(resource)) {
    | Some(Own(own)) => mutate(Obj.magic(own), value)
    /* A derived value has no source of its own to set. */
    | Some(Sources(_)) => ()
    | None => Signal.set(resource, Ready(value))
    }
  }
