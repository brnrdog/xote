// "New in 7.2" pill for docs content: <New /> in MDX, beside a heading's
// first line or inline in text; <New version="7.3" /> for a later release.
// Pages that are new as a whole carry `newIn` in docs.pages.mjs instead,
// which badges the sidebar and the page title.

// The release <New /> flags by default.
let release = "7.2"

// The release in the works, for what it brings (Async).
let next = "7.3"

@xote.component
let make = (~version=release) => <span class="new-badge"> {"New in " ++ version} </span>
