/***
How the server carries out a context's commands. One per context.
*/
type t<'viewer> = {
  context: string,
  /** `None` when the command does not decode. */
  handle: ('viewer, JSON.t) => promise<option<result<result<unit, JSON.t>, Kit.Denied.t>>>,
}

/** The outer result says whether this viewer may send commands at all. The inner
    one is what the context's rules decided. */
let make: (
  Kit.Commands.t<'command, 'error>,
  ('viewer, 'command) => promise<result<result<unit, 'error>, Kit.Denied.t>>,
) => t<'viewer>
