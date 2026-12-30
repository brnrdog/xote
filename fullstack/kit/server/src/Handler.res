type t<'viewer> = {
  context: string,
  handle: ('viewer, JSON.t) => promise<option<result<result<unit, JSON.t>, Kit.Denied.t>>>,
}

let make = (commands: Kit.Commands.t<'command, 'error>, handle) => {
  context: commands.context,
  handle: async (viewer, json) =>
    switch commands.command.decode(json) {
    | None => None
    | Some(command) =>
      Some(
        (await handle(viewer, command))->Result.map(decided =>
          decided->Result.mapError(commands.error.encode)
        ),
      )
    },
}
