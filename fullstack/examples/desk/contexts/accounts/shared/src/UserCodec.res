/* `encode` decides what reaches a browser. See `TicketCodec` for the warning. */
@@warning("+9")

let role = Kit.Codec.named(User.roleName, [Agent, Customer])

let user: Kit.Codec.t<User.t> = Kit.Codec.make(
  ~encode=({id, name, role: may}: User.t) => JSON.Object(
    dict{
      "id": JSON.String(id),
      "name": JSON.String(name),
      "role": role.encode(may),
    },
  ),
  ~decode=json =>
    switch json {
    | JSON.Object(dict{"id": JSON.String(id), "name": JSON.String(name), "role": roleJson}) =>
      role.decode(roleJson)->Option.map((role): User.t => {id, name, role})
    | _ => None
    },
)
