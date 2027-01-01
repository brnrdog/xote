/***
Reading a location, for the app's `screen` function.
*/

/** `/notes/a%20b` is `["notes", "a b"]`. Throws on a malformed `%`. */
let segments = (location: Router.location) =>
  location.pathname->String.split("/")->Array.filter(part => part != "")->Array.map(decodeURIComponent)

@new external searchParams: string => 'params = "URLSearchParams"
@send external getParam: ('params, string) => Null.t<string> = "get"

/** The first value of a query parameter. */
let param = (location: Router.location, name) =>
  searchParams(location.search)->getParam(name)->Null.toOption
