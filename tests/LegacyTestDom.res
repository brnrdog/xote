/* Zekr 1.x uses the v12 standard library's Dom.element. Its fixtures and
   Xote's class-typed nodes refer to the same JS DOM object. Keep these
   adapters in tests; they are not published or used by the renderer. */
external toNode: Dom.element => DomTypes.node = "%identity"
@get external nodeType: DomTypes.node => int = "nodeType"
external elementIdentity: DomTypes.node => Dom.element = "%identity"
let toElement = node =>
  if nodeType(node) == 1 {
    elementIdentity(node)
  } else {
    panic("Expected an element in the DOM test")
  }

let mount = (node, container) => View.mount(node, toNode(container))
let hydrate = (component, container) => Hydration.hydrate(component, toNode(container))
let peek = ref => View.Ref.peek(ref)->Option.map(toElement)
let get = ref => View.Ref.get(ref)->Option.map(toElement)
