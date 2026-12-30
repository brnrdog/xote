/***
How the server answers one query. A context's `server` package makes one for
each, and `main` passes them to `Server.make`.
*/
type t<'viewer> = {
  query: string,
  /** `None` when the input does not decode. */
  answer: ('viewer, JSON.t) => promise<option<result<JSON.t, Kit.Denied.t>>>,
}

/** The function decides what this viewer may see. Throw for a fault. */
let make: (
  Kit.Query.t<'input, 'output>,
  ('viewer, 'input) => promise<result<'output, Kit.Denied.t>>,
) => t<'viewer>
