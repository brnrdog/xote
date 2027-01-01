/***
The revision of what this process has shown, and the streams waiting for it to
go up. All of it is in memory, so an app runs as one process. Internal to Xote Live.
*/

/* `next` resolves with `false` after 20 quiet seconds, for a heartbeat. */
type wait = {mutable wake: option<bool => unit>}

type t = {process: string, mutable number: int, waits: Set.t<wait>}

@module("node:crypto") external randomUUID: unit => string = "randomUUID"

let make = () => {process: randomUUID(), number: 0, waits: Set.make()}

let revision = ({process, number}): Live.Wire.revision => {process, number}

/** Something may have changed: every stream sends a message. */
let raise = live => {
  live.number = live.number + 1
  live.waits->Set.toArray->Array.forEach(wait => wait.wake->Option.forEach(wake => wake(true)))
}

let next = (live, wait, ~seen) =>
  if live.number > seen {
    Promise.resolve(true)
  } else {
    Promise.make((resolve, _) => {
      let timer = ref(None)
      let wake = changed => {
        timer.contents->Option.forEach(clearTimeout)
        wait.wake = None
        live.waits->Set.delete(wait)->ignore
        resolve(changed)
      }
      timer := Some(setTimeout(() => wake(false), 20_000))
      wait.wake = Some(wake)
      live.waits->Set.add(wait)
    })
  }

/** Server-sent events: `message` at once, and again after each `raise`. It gives
    the event, its data, and whether the stream ends there.

    The stream asks for one message at a time, and only once the previous one is
    on its way. So there is never more than one round of answering in progress,
    and however many changes come meanwhile, one more round covers them. */
let stream = (live, ~message) => {
  let wait = {wake: None}
  let seen = ref(-1)
  let over = ref(false)
  Web.Stream.make(
    {
      pull: async controller => {
        let changed = await next(live, wait, ~seen=seen.contents)
        if !over.contents {
          if changed {
            seen := live.number
            let (event, data, last) = await message()
            if !over.contents {
              controller->Web.Stream.enqueue(Web.bytes(`event: ${event}\ndata: ${data}\n\n`))
              if last {
                over := true
                controller->Web.Stream.close
              }
            }
          } else {
            controller->Web.Stream.enqueue(Web.bytes(": still here\n\n"))
          }
        }
      },
      cancel: () => {
        over := true
        wait.wake->Option.forEach(wake => wake(false))
      },
    },
    {highWaterMark: 0},
  )
}
