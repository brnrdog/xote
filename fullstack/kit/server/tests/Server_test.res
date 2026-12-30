/* `Server` with a tiny app of its own. */

open Testing.Test

@new external request: (string, {"headers": dict<string>}) => Web.Request.t = "Request"
@send external body: Web.Response.t => promise<string> = "text"

let whoami = {Kit.Query.name: "whoami", input: Kit.Codec.string, output: Kit.Codec.string}
let effects = ref(0)

let screen = (location: Router.location) =>
  Kit.Screen.make(~title=answer => answer, ~needs=Kit.Needs.ask(whoami, location.pathname), ~view=page =>
    View.LazyComponent(
      () => {
        /* As the rule says: an effect of a component goes inside `onMount`. */
        View.onMount(() =>
          Effect.run(() => {
            let _ = Signal.get(Router.location())
            effects := effects.contents + 1
            None
          })
        )
        Html.p(
          ~children=[
            View.signalText(() => Signal.get(page.data)),
            /* The process has one location: it must be this request's. */
            View.signalText(() => ` in ${Signal.get(Router.location()).pathname}.`),
          ],
          (),
        )
      },
    )
  )

let app: Kit.App.t = {
  screen,
  denied: _ => Kit.Screen.make(~title=_ => "Denied", ~needs=Kit.Needs.none, ~view=_ => View.null()),
  signIn: _ => "/sign-in",
}

let pause = () => Promise.make((resolve, _) => setTimeout(resolve, Math.Int.random(0, 8))->ignore)

let config = (~answer): Server.config<string> => {
  app,
  document: ({title, content, data}) => `${title}|${content}|${data}`,
  build: "b",
  viewer: async request => {
    await pause()
    request.headers->Web.Headers.get("x-user")->Option.getOr("nobody")
  },
  viewerKey: viewer => viewer,
  answers: [Server.answer(whoami, answer)],
  handlers: [],
  routes: (_, ~changed as _) => None,
  log: (~reference as _, _) => (),
}

testAsync("500 renders at once do not mix people, locations or answers", async () => {
  let server = Server.make(
    config(~answer=async (viewer, path) => {
      await pause()
      Ok(`<${viewer}> at ${path}`)
    }),
  )
  let numbers = Array.fromInitializer(~length=500, i => i)
  let pages = await Promise.all(
    numbers->Array.map(async i => {
      let headers = dict{"x-user": `user${Int.toString(i)}`}
      let page = await server(request(`http://app/at${Int.toString(i)}`, {"headers": headers}))
      await body(page)
    }),
  )
  pages->Array.forEachWithIndex((page, i) => {
    let i = Int.toString(i)
    let named = page->String.match(/user\d+|\/at\d+/g)->Option.getOr([])->Array.keepSome
    /* Title, content, and in the data the question and its answer. */
    equal(
      named->Set.fromArray->Set.values->Array.fromIterator->Array.toSorted(String.compare),
      [`/at${i}`, `user${i}`],
    )
  })
  /* Nothing a request made is still listening. */
  Router.initSSR(~pathname="/later", ())
  equal(effects.contents, 0)
})

testAsync("text from an answer cannot end the script element", async () => {
  let server = Server.make(config(~answer=async (_, _) => Ok("</SCRIPT><img src=x>")))
  let page = await body(await server(request("http://app/", {"headers": dict{}})))
  let data = page->String.split("|")->Array.at(-1)->Option.getOrThrow
  equal(data->String.includes("</SCRIPT>"), false)
  equal(page->String.split("|")->Array.getUnsafe(1)->String.includes("<img"), false)
})

testAsync("a fault gives a 500 and a reference, and no details", async () => {
  let logged = []
  let server = Server.make({
    ...config(~answer=async (_, _) => JsError.throwWithMessage("the secret detail")),
    log: (~reference, details) => logged->Array.push((reference, details)),
  })
  let response = await server(request("http://app/", {"headers": dict{}}))
  equal(response.status, 500)
  let page = await body(response)
  equal(page->String.includes("secret"), false)
  switch logged {
  | [(reference, details)] =>
    equal(page->String.includes(reference), true)
    equal(details->String.includes("the secret detail"), true)
  | _ => equal(Array.length(logged), 1)
  }
})

let messageOf = fn =>
  switch fn() {
  | _ => ""
  | exception JsExn(error) => error->JsExn.message->Option.getOr("")
  }

test("two answers for one query stop the server at the start", () => {
  let config = config(~answer=async (_, _) => Ok(""))
  let twice = messageOf(() =>
    Server.make({...config, answers: [...config.answers, ...config.answers]})
  )
  equal(twice->String.startsWith(`Two answers for "whoami"`), true)
})

testAsync("a query without an answer fails, and the log says what to add where", async () => {
  let logged = []
  let server = Server.make({
    ...config(~answer=async (_, _) => Ok("")),
    answers: [],
    log: (~reference as _, details) => logged->Array.push(details),
  })
  equal((await server(request("http://app/", {"headers": dict{}}))).status, 500)
  equal(
    logged,
    [`No answer for the query "whoami". Add a Server.answer for it to \`answers\` in the Service.res of its context.`],
  )
})

@val @scope("process") external activeResources: unit => array<string> = "getActiveResourcesInfo"
let timeouts = () => activeResources()->Array.filter(name => name == "Timeout")->Array.length

testAsync("answers carry the revision from before they were made", async () => {
  let change = ref(() => ())
  let server = Server.make({
    ...config(~answer=async (_, _) => {
      change.contents()
      Ok("x")
    }),
    routes: (_, ~changed) => {
      change := changed
      None
    },
  })
  let page = await body(await server(request("http://app/", {"headers": dict{}})))
  equal(page->String.includes(`"number":0`), true)
})

testAsync("a stream that is dropped leaves nothing waiting", async () => {
  let server = Server.make(config(~answer=async (_, _) => Ok("x")))
  let page = await body(await server(request("http://app/", {"headers": dict{}})))
  let stamp =
    page->String.match(/"stamp":"([^"]+)"/)->Option.flatMap(found => found[1])->Option.flatMap(x => x)->Option.getOrThrow
  let before = timeouts()
  let response = await server(
    request(`http://app/_live?stamp=${stamp}&questions=[]`, {"headers": dict{}}),
  )
  let read: Web.Response.t => promise<unit => promise<unit>> = %raw(`async function (response) {
    const reader = response.body.getReader()
    await reader.read()
    reader.read().catch(() => {})
    await new Promise(resolve => setTimeout(resolve, 5))
    return () => reader.cancel()
  }`)
  let cancel = await read(response)
  equal(timeouts(), before + 1)
  await cancel()
  equal(timeouts(), before)
})

testAsync("a route that fails is logged like anything else, with the same reference", async () => {
  let logged = []
  let server = Server.make({
    ...config(~answer=async (_, _) => Ok("")),
    routes: (_, ~changed as _) => Some(Promise.reject(Failure("locked"))),
    log: (~reference, _) => logged->Array.push(reference),
  })
  let response = await server(request("http://app/sign-in", {"headers": dict{}}))
  equal(response.status, 500)
  equal(await body(response), `Something went wrong. Reference: ${logged->Array.join(",")}`)
})
