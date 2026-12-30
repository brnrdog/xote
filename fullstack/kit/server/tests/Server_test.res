/* `Server` with a tiny app of its own. */

open Testing.Test

@new external request: (string, {"headers": dict<string>}) => Web.Request.t = "Request"
@send external body: Web.Response.t => promise<string> = "text"

let whoami = Kit.Query.make(~name="whoami", ~input=Kit.Codec.string, ~output=Kit.Codec.string)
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
  queries: [Kit.Query.name(whoami)],
  answers: [Answer.make(whoami, answer)],
  handlers: [],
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
      let page = await server.handle(request(`http://desk/at${Int.toString(i)}`, {"headers": headers}))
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
  let page = await body(await server.handle(request("http://desk/", {"headers": dict{}})))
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
  let response = await server.handle(request("http://desk/", {"headers": dict{}}))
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

test("a query without an answer, or with two, stops the server at the start", () => {
  let config = config(~answer=async (_, _) => Ok(""))
  let missing = messageOf(() => Server.make({...config, answers: []}))
  equal(missing->String.startsWith(`No answer for the query "whoami".`), true)
  let twice = messageOf(() =>
    Server.make({...config, answers: [...config.answers, ...config.answers]})
  )
  equal(twice->String.startsWith(`Two answers for "whoami"`), true)
})
