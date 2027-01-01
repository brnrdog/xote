/* How a person travels. What is not here, such as the email, stays on the server. */

open Live.Codec

let role = named(User.roleName, [Agent, Customer])

let user = object((s): User.t => {
  id: s.field("id", string),
  name: s.field("name", string),
  role: s.field("role", role),
})
