/** The native class shared by DOM nodes. */
@instanceOf("EventTarget")
type eventTarget

/** A node, including text, comment, element and document fragment nodes. */
@instanceOf("Node")
type node = private eventTarget

/** A native browser event. */
@instanceOf("Event")
type event
