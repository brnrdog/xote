/***
A screen: what it needs to know, and how it shows that. The view is only called
with data, so it has no loading or error state of its own. See `Page` for what
it may do with it.
*/

/** A screen on show: its pages and what they render. */
type opened

type t = {
  /** Every question of the screen and its frame, for tests to compare. */
  questions: array<Answers.question>,
  open_: (Answers.t, Connection.t) => result<opened, Denied.t>,
}

let make: (
  ~title: 'data => string,
  ~needs: Needs.t<'data>,
  ~view: Page.t<'data> => View.node,
) => t

/**
Puts a view with needs of its own around a screen, such as the app's header.
`view` receives its own page and the screen's content. The two do not see each
other's data. If both need the same answer, both ask, and it is sent once.
*/
let frame: (t, ~needs: Needs.t<'data>, ~view: (Page.t<'data>, View.node) => View.node) => t

/** Instead of a screen, for an address that has none. The app's `denied` screen
    is shown, and the page has the matching status code. */
let denied: Denied.t => t

/* What follows is for `Client` and the server. */

let title: opened => string
let node: opened => View.node

/** Shows new answers. `Error`, and nothing written, if one of them is denied. */
let show: (opened, Answers.t) => result<unit, Denied.t>
