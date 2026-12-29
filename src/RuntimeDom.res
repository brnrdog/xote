let svgNamespace = "http://www.w3.org/2000/svg"

let svgTags = [
  "svg",
  "path",
  "circle",
  "ellipse",
  "line",
  "polygon",
  "polyline",
  "rect",
  "g",
  "defs",
  "clipPath",
  "mask",
  "pattern",
  "marker",
  "symbol",
  "use",
  "text",
  "tspan",
  "image",
  "foreignObject",
  "linearGradient",
  "radialGradient",
  "stop",
  "filter",
  "feBlend",
  "feColorMatrix",
  "feComposite",
  "feFlood",
  "feGaussianBlur",
  "feMerge",
  "feMergeNode",
  "feOffset",
  "animate",
  "animateTransform",
  "desc",
  "title",
  "metadata",
]

let svgTagSet: Dict.t<bool> = {
  let d = Dict.make()
  svgTags->Array.forEach(tag => d->Dict.set(tag, true))
  d
}

let isSvgTag = (tag: string): bool => svgTagSet->Dict.get(tag)->Option.isSome

@val @scope("document") external createElement: string => DomTypes.node = "createElement"
@val @scope("document")
external createElementNS: (string, string) => DomTypes.node = "createElementNS"
@val @scope("document") external createTextNode: string => DomTypes.node = "createTextNode"
@val @scope("document")
external createDocumentFragment: unit => DomTypes.node = "createDocumentFragment"
@val @scope("document") external createComment: string => DomTypes.node = "createComment"
@val @scope("document")
external getElementById: string => Nullable.t<DomTypes.node> = "getElementById"

@get external getNextSibling: DomTypes.node => Nullable.t<DomTypes.node> = "nextSibling"
@get external getFirstChild: DomTypes.node => Nullable.t<DomTypes.node> = "firstChild"
@get external getParentNode: DomTypes.node => Nullable.t<DomTypes.node> = "parentNode"

/* Read when called, never at module load: the server has no document. */
let documentBody: unit => DomTypes.node = %raw(`function () { return document.body }`)

/* Remove `start`, `end_` and everything between them, wherever they are now:
   what a region inserted between its own anchors after it first rendered —
   a keyed row, a replaced pass — goes too. */
let removeRange: (DomTypes.node, DomTypes.node) => unit = %raw(`function (start, end) {
  let node = start
  while (node !== null) {
    const next = node.nextSibling
    node.remove()
    if (node === end) break
    node = next
  }
}`)

let isDocumentFragment: DomTypes.node => bool = %raw(`function (node) {
  return node != null && node.nodeType === 11
}`)

@send
external addEventListener: (DomTypes.node, string, DomTypes.event => unit) => unit = "addEventListener"
@send external appendChild: (DomTypes.node, DomTypes.node) => unit = "appendChild"
@send external remove: DomTypes.node => unit = "remove"
@send external setAttribute: (DomTypes.node, string, string) => unit = "setAttribute"
@send external removeAttribute: (DomTypes.node, string) => unit = "removeAttribute"
@send external replaceChild: (DomTypes.node, DomTypes.node, DomTypes.node) => unit = "replaceChild"
@send external insertBefore: (DomTypes.node, DomTypes.node, DomTypes.node) => unit = "insertBefore"
@set external setTextContent: (DomTypes.node, string) => unit = "textContent"

/* Write text into a node that holds only text: a text node's own data, or an
   element whose single child is the text node written before. Updating that
   node's data keeps it; `textContent` would drop it and make a new one on
   every write. An element with no text yet, or with anything else in it, gets
   `textContent`. */
let writeText: (DomTypes.node, string) => unit = %raw(`function (node, value) {
  const first = node.firstChild
  if (first !== null && first.nodeType === 3 && first.nextSibling === null) {
    first.data = value
  } else {
    node.textContent = value
  }
}`)
@set external setValue: (DomTypes.node, string) => unit = "value"
@set external setChecked: (DomTypes.node, bool) => unit = "checked"
@set external setDisabled: (DomTypes.node, bool) => unit = "disabled"

let createElementForTag = (tag: string): DomTypes.node =>
  isSvgTag(tag) ? createElementNS(svgNamespace, tag) : createElement(tag)

let removeAttrOrProp = (el: DomTypes.node, key: string): unit => {
  switch key {
  | "value" => setValue(el, "")
  | "checked" => setChecked(el, false)
  | "disabled" => setDisabled(el, false)
  | _ => removeAttribute(el, key)
  }
}

/* The value is nullable: `null`/`undefined` (a `None` coming out of an optional
 attribute, or an untyped JSX value that resolved to nothing) removes the
 attribute instead of writing the string "undefined". That is what
 presence-based selectors such as `[data-open]` need — an attribute that is
 always present, even as `""`, is always matched. */
let setAttrOrProp = (el: DomTypes.node, key: string, value: Nullable.t<string>): unit => {
  switch value->Nullable.toOption {
  | None => removeAttrOrProp(el, key)
  | Some(value) =>
    switch key {
    | "value" => setValue(el, value)
    | "checked" => setChecked(el, value == "true")
    | "disabled" => setDisabled(el, value == "true")
    | _ if RuntimeAttr.isBoolean(key) =>
      if RuntimeAttr.shouldRenderBoolean(value) {
        setAttribute(el, key, "")
      } else {
        removeAttribute(el, key)
      }
    | _ => setAttribute(el, key, value)
    }
  }
}
