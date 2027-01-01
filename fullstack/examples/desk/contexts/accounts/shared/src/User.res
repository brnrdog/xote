/* Who can use the desk. Domain module: no signals, no `Live`, no clock. */

type role = Agent | Customer
type t = {id: string, name: string, role: role}

let roleName = role =>
  switch role {
  | Agent => "agent"
  | Customer => "customer"
  }
