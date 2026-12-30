/***
Everything a context can be told to do. There is one value per context, because
its commands are already the cases of one variant. A screen sends one through
`Page.action`, and the server carries it out in the context's `Server.handler`.
*/
type t<'command, 'error> = {
  context: string,
  command: Codec.t<'command>,
  error: Codec.t<'error>,
}

let make: (
  ~context: string,
  ~command: Codec.t<'command>,
  ~error: Codec.t<'error>,
) => t<'command, 'error>
