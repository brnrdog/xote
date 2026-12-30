/***
Reading a location, for the app's `screen` function.
*/

/** `/tickets/a%20b` is `["tickets", "a b"]`. Throws on a malformed `%`. */
let segments: Router.location => array<string>

/** The first value of a query parameter. */
let param: (Router.location, string) => option<string>

/** Path and query, without the hash. */
let href: Router.location => string
