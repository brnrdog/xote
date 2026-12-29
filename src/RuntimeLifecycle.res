/* Internal: work that has to wait until rendered DOM is in place — element refs
   and `onMount` callbacks.

   Rendering builds DOM detached and inserts it at the end: `View.mount` appends
   the finished tree, a fragment pass appends its children to a container that
   is already in the page, a keyed reconcile places its rows once they are all
   built. Every one of those operations runs through `rendering`, and whatever
   the render scheduled is held until the outermost one returns, so a callback
   always sees its DOM inserted, along with every ref in it. Refs are handed
   over before any `onMount` runs, so a component's `onMount` can read the refs
   of everything it rendered.

   Each scheduled entry belongs to the region rendering when it was scheduled.
   A region released before the flush — a failed subtree an error boundary
   replaced, a pass that a later pass already superseded — takes its entries
   with it, so nothing runs for DOM that never made it into the page.

   An entry scheduled inside a `View.Suspense` that is still waiting for its
   resources is held by that suspense instead of running: the subtree is in the
   page but not shown. When the wait ends, the held entries go back into the
   queue on a microtask — after the update that ended it has finished and the
   subtree is visible — and each is checked again then: one whose region went
   in the meantime is dropped, and one whose own suspense waits again is held
   again. */

type entry = RuntimeContext.scheduled = {
  mutable live: bool,
  run: unit => unit,
  suspense: Nullable.t<RuntimeContext.suspense>,
}

/* How many render operations are in progress; entries flush when it drops back
   to zero. */
let depth = ref(0)

/* Server rendering produces markup, not DOM: nothing is ever inserted, so
   nothing scheduled there runs. */
let onServer = ref(0)

/* Read at call time: a module can load before a test or a bundler's shim has
   defined `document`. */
let noDocument: unit => bool = %raw(`function () { return typeof document === "undefined" }`)

let refs: array<entry> = []
let mounts: array<entry> = []

/* Entries scheduled outside any render operation — by a component function
   called eagerly, as in `View.mount(app(), container)`. They belong to
   whichever mount or hydration comes next, not to an unrelated update that
   happens to finish first, so only those (or a microtask, if none comes) take
   them. */
let eagerRefs: array<entry> = []
let eagerMounts: array<entry> = []

let takeAll = (queue: array<'a>): array<'a> => {
  let taken = Array.copy(queue)
  queue->Array.splice(~start=0, ~remove=Array.length(queue), ~insert=[])
  taken
}

/* Drop what a failed render operation scheduled: everything past `mark`. */
let discardFrom = (queue: array<entry>, mark: int): unit =>
  if Array.length(queue) > mark {
    queue
    ->Array.splice(~start=mark, ~remove=Array.length(queue) - mark, ~insert=[])
    ->ignore
  }

let discardAll = (queue: array<entry>): unit =>
  takeAll(queue)->Array.forEach(entry => entry.live = false)

let heldRefs = (suspense: RuntimeContext.suspense) => suspense.heldRefs
let heldMounts = (suspense: RuntimeContext.suspense) => suspense.heldMounts

/* Run every live entry, even when one throws: the rest of the batch still
   belongs to DOM that is in the page. The first failure is kept for the end.
   An entry whose suspense, or an enclosing one, still waits is held there. */
let runAll = (
  entries: array<entry>,
  ~held: RuntimeContext.suspense => array<entry>,
  ~failure: ref<option<exn>>,
): unit =>
  entries->Array.forEach(entry =>
    if entry.live {
      switch RuntimeContext.waitingSuspense(entry.suspense) {
      | Some(suspense) => held(suspense)->Array.push(entry)->ignore
      | None => {
          entry.live = false
          try {
            entry.run()
          } catch {
          | exn =>
            if failure.contents == None {
              failure := Some(exn)
            }
          }
        }
      }
    }
  )

/* Refs first, then mounts, until nothing is left: a callback that renders
   something schedules more, which its own render operation flushes, so each
   round only runs what was queued before it started. A failure is thrown once
   both queues are empty. */
let flush = (): unit => {
  let failure = ref(None)
  while Array.length(refs) > 0 || Array.length(mounts) > 0 {
    runAll(takeAll(refs), ~held=heldRefs, ~failure)
    runAll(takeAll(mounts), ~held=heldMounts, ~failure)
  }
  switch failure.contents {
  | Some(exn) => throw(exn)
  | None => ()
  }
}

/* Put the eager entries ahead of the ones the mount itself scheduled: the
   component that scheduled them is the one being mounted. */
let adoptEager = (): unit => {
  refs->Array.splice(~start=0, ~remove=0, ~insert=takeAll(eagerRefs))
  mounts->Array.splice(~start=0, ~remove=0, ~insert=takeAll(eagerMounts))
}

/* Run `fn` as a render operation. `~root` marks the operations that insert a
   tree a component function may have been called eagerly for — `View.mount`,
   `Hydration.hydrate` — and so take the eager entries. An operation that
   throws drops what it scheduled, at any depth: a boundary may catch the
   failure further out, and what the failed render queued must not outlive it. */
let rendering = (~root: bool=false, fn: unit => 'a): 'a => {
  let refMark = Array.length(refs)
  let mountMark = Array.length(mounts)
  depth := depth.contents + 1
  let result = try {
    fn()
  } catch {
  | exn => {
      depth := depth.contents - 1
      discardFrom(refs, refMark)
      discardFrom(mounts, mountMark)
      if depth.contents == 0 && root {
        discardAll(eagerRefs)
        discardAll(eagerMounts)
      }
      throw(exn)
    }
  }
  depth := depth.contents - 1
  if depth.contents == 0 {
    if root {
      adoptEager()
    }
    flush()
  }
  result
}

let serverRendering = (): bool => onServer.contents > 0

let server = (fn: unit => 'a): 'a => {
  onServer := onServer.contents + 1
  try {
    let result = fn()
    onServer := onServer.contents - 1
    result
  } catch {
  | exn => {
      onServer := onServer.contents - 1
      throw(exn)
    }
  }
}

@val external queueMicrotask: (unit => unit) => unit = "queueMicrotask"

let microtaskPending = ref(false)

/* Queue `run` for after the current render operation, owned by the region
   rendering now. Scheduled outside one, it waits for the next mount or
   hydration, or for a microtask if none comes. Nothing is scheduled where
   there is no document to insert into. */
let schedule = (queue: array<entry>, ~eager: array<entry>, run: unit => unit): unit =>
  if onServer.contents == 0 && !noDocument() {
    let entry = {live: true, run, suspense: RuntimeContext.suspenseOf(RuntimeContext.current.contents)}
    RuntimeOwner.track(RuntimeOwner.addDisposer, () => entry.live = false)
    if depth.contents > 0 {
      queue->Array.push(entry)->ignore
    } else {
      eager->Array.push(entry)->ignore
      if !microtaskPending.contents {
        microtaskPending := true
        queueMicrotask(() => {
          microtaskPending := false
          if depth.contents == 0 {
            adoptEager()
            flush()
          }
        })
      }
    }
  }

/* Hand `element` to `ref` once it is inserted, and take it back when the
   region that rendered it is released — unless the ref has since moved on to
   another element. */
let attachRef = (ref: RuntimeNode.elementRef, element: DomTypes.node): unit => {
  schedule(refs, ~eager=eagerRefs, () => {
    Signal.set(ref.element, Some(element))
    switch ref.callback->Nullable.toOption {
    | Some(callback) => Signal.untrack(() => callback(element))
    | None => ()
    }
  })
  RuntimeOwner.track(RuntimeOwner.addDisposer, () =>
    switch Signal.peek(ref.element) {
    | Some(current) if current === element => Signal.set(ref.element, None)
    | _ => ()
    }
  )
}

/* Run `run` with the refs of the render operation in progress, ahead of every
   ref scheduled after it and of every `onMount`. For work that puts rendered
   DOM in its place — a portal's content — which those callbacks expect to find
   there. */
let insertion = (run: unit => unit): unit => schedule(refs, ~eager=eagerRefs, run)

/* Run `fn` once the component calling it is in the document. It runs under the
   component's region, so `onCleanup` and `Effect.run` inside it belong to the
   component, and under the component's context and error boundary. */
let onMount = (fn: unit => unit): unit => {
  let owner = RuntimeOwner.currentOwner.contents
  let run = RuntimeContext.bind(() => {
    switch owner {
    | Some(owner) => RuntimeOwner.runWithOwner(owner, () => Signal.untrack(fn))
    | None => Signal.untrack(fn)
    }
    None
  })
  schedule(mounts, ~eager=eagerMounts, () => ignore(run()))
}

/* Run `fn` when the region rendering now is released. Release happens inside
   whichever update removed the region, so `fn` runs untracked. */
let onCleanup = (fn: unit => unit): unit =>
  RuntimeOwner.track(RuntimeOwner.addDisposer, () => Signal.untrack(fn))

/* Entries whose suspense stopped waiting, back in the queue on the next
   microtask: by then the update that ended the wait has finished, the region
   that scheduled each entry is either still there or released, and the
   subtree has been shown. */
let releasedRefs: array<entry> = []
let releasedMounts: array<entry> = []
let releasePending = ref(false)

let releaseHeld = (suspense: RuntimeContext.suspense): unit => {
  releasedRefs->Array.pushMany(takeAll(suspense.heldRefs))
  releasedMounts->Array.pushMany(takeAll(suspense.heldMounts))
  if !releasePending.contents {
    releasePending := true
    queueMicrotask(() => {
      releasePending := false
      refs->Array.pushMany(takeAll(releasedRefs))
      mounts->Array.pushMany(takeAll(releasedMounts))
      if depth.contents == 0 {
        flush()
      }
    })
  }
}

/* Make `suspense` wait for one more thing, and return what ends the wait.
   Ending it is idempotent. When the last wait ends, what the suspense held is
   released (see `releaseHeld`). */
let suspendOn = (suspense: RuntimeContext.suspense): (unit => unit) => {
  Signal.update(suspense.pending, count => count + 1)
  let waiting = ref(true)
  () =>
    if waiting.contents {
      waiting := false
      Signal.update(suspense.pending, count => count - 1)
      if Signal.peek(suspense.pending) == 0 {
        releaseHeld(suspense)
      }
    }
}

let nearestSuspense = (): option<RuntimeContext.suspense> =>
  RuntimeContext.suspenseOf(RuntimeContext.current.contents)->Nullable.toOption

/* `suspendOn` the nearest suspense. Outside any suspense there is nothing to
   wait on. */
let suspend = (): (unit => unit) =>
  switch nearestSuspense() {
  | None => () => ()
  | Some(suspense) => suspendOn(suspense)
  }

/* One resource's share of a suspense's `inFlight` count: `start` when a fetch
   begins, `finish` when the latest one settles or nothing will settle it any
   more. A resource counts once however many fetches replace each other, so
   both are idempotent: `start` while counted and `finish` while not do
   nothing. */
type flight = {
  start: unit => unit,
  finish: unit => unit,
}

let noFlight = {start: () => (), finish: () => ()}

let flightOn = (suspense: RuntimeContext.suspense): flight => {
  let counted = ref(false)
  {
    start: () =>
      if !counted.contents {
        counted := true
        Signal.update(suspense.inFlight, count => count + 1)
      },
    finish: () =>
      if counted.contents {
        counted := false
        Signal.update(suspense.inFlight, count => count - 1)
      },
  }
}

/* `flightOn` the nearest suspense, or nothing outside one. */
let flight = (): flight =>
  switch nearestSuspense() {
  | None => noFlight
  | Some(suspense) => flightOn(suspense)
  }
