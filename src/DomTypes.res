/* Native DOM classes used by the renderer. A rendered node can also be a text
   node, comment or document fragment, not only an Element. */
@instanceOf("EventTarget")
type eventTarget

@instanceOf("Node")
type node = private eventTarget

@instanceOf("Event")
type event
