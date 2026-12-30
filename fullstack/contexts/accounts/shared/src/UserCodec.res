let user: Kit.Codec.t<User.t> = Kit.Codec.make(
  ~encode=({id, name, role}: User.t) => JSON.Object(
    dict{
      "id": JSON.String(id),
      "name": JSON.String(name),
      "role": JSON.String(User.roleName(role)),
    },
  ),
  ~decode=json =>
    switch json {
    | JSON.Object(dict{
        "id": JSON.String(id),
        "name": JSON.String(name),
        "role": JSON.String(role),
      }) =>
      User.roleOfName(role)->Option.map((role): User.t => {id, name, role})
    | _ => None
    },
)
