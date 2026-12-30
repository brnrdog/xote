/* Who can use the desk. Domain module: no signals, no kit, no clock. */

type role = Agent | Customer
type t = {id: string, name: string, role: role}

let roleName = role =>
  switch role {
  | Agent => "agent"
  | Customer => "customer"
  }

let roleOfName = name =>
  switch name {
  | "agent" => Some(Agent)
  | "customer" => Some(Customer)
  | _ => None
  }

/* Changes when a person's rights change, so that their open pages reload. */
let key = user =>
  switch user {
  | Some({id, role}) => `${id} ${roleName(role)}`
  | None => "nobody"
  }
