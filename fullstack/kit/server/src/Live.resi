/***
The revision of what this process has shown, and the streams waiting for it to
go up. All of it is in memory, so an app runs as one process. Internal to the
kit.
*/
type t

let make: unit => t
let revision: t => Kit.Wire.revision

/** Something may have changed: every stream sends a message. */
let raise: t => unit

/** Server-sent events: `message` at once, and again after each `raise`. It gives
    the event, its data, and whether the stream ends there. */
let stream: (t, ~message: unit => promise<(string, string, bool)>) => Web.Stream.t
