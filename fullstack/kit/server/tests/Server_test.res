/* `Server` with a tiny app of its own. */

open Testing.Test

@new external request: (string, {"headers": dict<string>}) => Web.Request.t = "Request"
@send external body: Web.Response.t => promise<string> = "text"

let whoami = {Kit.Query.name: "whoami", input: Kit.Codec.string, output: Kit.Codec.string}
let effects = ref(0)

let screen = (location: Router.location) =>
  Kit.Screen.make(
    ~title=answer => answer,
    ~needs=Kit.Needs.ask(whoami, location.pathname),
    ~view=page => View.LazyComponent(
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
    ),
  )

let app: Kit.App.t = {
  screen,
  denied: _ => Kit.Screen.make(~title=_ => "Denied", ~needs=Kit.Needs.none, ~view=_ => View.null()),
  signIn: _ => "/sign-in",
}

@module("node:fs") external mkdtempSync: string => string = "mkdtempSync"
@module("node:fs") external writeFileSync: (string, string) => unit = "writeFileSync"
@module("node:fs") external rmSync: (string, {"recursive": bool}) => unit = "rmSync"
@module("node:os") external tmpdir: unit => string = "tmpdir"
@module("node:test") external after: (unit => unit) => unit = "after"
let assets = mkdtempSync(tmpdir() ++ "/kit-")
writeFileSync(assets ++ "/client.js", "script")
after(() => rmSync(assets, {"recursive": true}))

let pause = () => Promise.make((resolve, _) => setTimeout(resolve, Math.Int.random(0, 8))->ignore)

/* Whoever the header names. */
let session: Session.t<string> = {
  viewer: async request => {
    await pause()
    request.headers->Web.Headers.get("x-user")
  },
  key: user => user,
}

let config = (~answer, ~routes=[]): Server.config<string> => {
  app,
  assets,
  session,
  contexts: [
    Server.context(
      ~answers=[
        Server.publicAnswer(whoami, (user, path) => answer(user->Option.getOr("nobody"), path)),
      ],
      ~routes,
    ),
  ],
  log: (~reference as _, _) => (),
}

let get = (server, url) => server(request(url, {"headers": dict{}}))
@new
external posting: (
  string,
  {"method": string, "headers": dict<string>, "body": string},
) => Web.Request.t = "Request"
let post = (server, url, ~headers=dict{}, ~from="http://app", body) =>
  server(
    posting(
      url,
      {"method": "POST", "headers": Dict.assign(dict{"origin": from}, headers), "body": body},
    ),
  )

/* What is inside the element with the page's data, and what is before it. */
let parts = page =>
  switch page->String.split(`id="page-data">`) {
  | [before, data] => (before, data->String.split("</script>")->Array.getUnsafe(0))
  | _ => JsError.throwWithMessage("No page data in: " ++ page)
  }
let stampOf = page =>
  page
  ->String.match(/"stamp":"([^"]+)"/)
  ->Option.flatMap(found => found[1])
  ->Option.flatMap(x => x)
  ->Option.getOrThrow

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
  let (before, data) = parts(await body(await server->get("http://app/")))
  equal(data->String.includes("</SCRIPT>"), false)
  equal(data->String.includes("img src"), true)
  equal(before->String.includes("<img"), false)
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
    Server.make({...config, contexts: [...config.contexts, ...config.contexts]})
  )
  equal(twice->String.startsWith(`Two answers for "whoami"`), true)
})

testAsync("a query without an answer fails, and the log says what to add where", async () => {
  let logged = []
  let server = Server.make({
    ...config(~answer=async (_, _) => Ok("")),
    contexts: [],
    log: (~reference as _, details) => logged->Array.push(details),
  })
  equal((await server(request("http://app/", {"headers": dict{}}))).status, 500)
  equal(
    logged,
    [
      `No answer for the query "whoami". Add a Server.answer for it to the \`answers\` of its Server.context.`,
    ],
  )
})

@val @scope("process") external activeResources: unit => array<string> = "getActiveResourcesInfo"
let timeouts = () => activeResources()->Array.filter(name => name == "Timeout")->Array.length

testAsync("answers carry the revision from before they were made", async () => {
  let change = ref(async () => ())
  let server = Server.make(config(~answer=async (_, _) => {
      await change.contents()
      Ok("x")
    }, ~routes=[Server.post("/change", async (_, _) => Ok(Web.text(~status=200, "")))]))
  change := (async () => (await server->post("http://app/change", ""))->ignore)
  let page = await body(await server->get("http://app/"))
  equal(page->String.includes(`"number":0`), true)
})

testAsync("a stream that is dropped leaves nothing waiting", async () => {
  let server = Server.make(config(~answer=async (_, _) => Ok("x")))
  let page = await body(await server(request("http://app/", {"headers": dict{}})))
  let stamp = stampOf(page)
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
    ...config(
      ~answer=async (_, _) => Ok(""),
      ~routes=[Server.post("/sign-in", (_, _) => Promise.reject(Failure("locked")))],
    ),
    log: (~reference, _) => logged->Array.push(reference),
  })
  let response = await server->post("http://app/sign-in", "")
  equal(response.status, 500)
  equal(await body(response), `Something went wrong. Reference: ${logged->Array.join(",")}`)
})

testAsync("a form from another site never reaches its function", async () => {
  let calls = []
  let form = Server.post("/form", async (_, field) => {
    calls->Array.push((field("a"), field("none")))
    Error(Web.text(~status=200, "seen"))
  })
  let server = Server.make(config(~answer=async (_, _) => Ok(""), ~routes=[form]))
  equal((await server->post("http://app/form", ~from="https://evil.test", "a=1")).status, 403)
  equal((await server->post("http://app/form", ~from="null", "a=1")).status, 403)
  equal(
    (
      await server(posting("http://app/form", {"method": "POST", "headers": dict{}, "body": "a=1"}))
    ).status,
    403,
  )
  equal(calls, [])
  equal(await body(await server->post("http://app/form", "a=1+%26+2")), "seen")
  equal(calls, [("1 & 2", "")])
})

testAsync("only a form that changed something wakes the open screens", async () => {
  let server = Server.make(
    config(
      ~answer=async (_, _) => Ok(""),
      ~routes=[
        Server.post("/yes", async (_, _) => Ok(Web.text(~status=200, ""))),
        Server.post("/no", async (_, _) => Error(Web.text(~status=200, ""))),
      ],
    ),
  )
  let revision = async () =>
    (await body(await server->get("http://app/")))
    ->String.match(/"number":(\d+)/)
    ->Option.flatMap(found => found[1])
  let _ = await server->post("http://app/no", "")
  equal(await revision(), Some(Some("0")))
  let _ = await server->post("http://app/yes", "")
  equal(await revision(), Some(Some("1")))
})

let shout: Kit.Commands.t<string, string> = {
  context: "shouting",
  command: Kit.Codec.string,
  error: Kit.Codec.string,
}

testAsync("a visitor's question and command are denied without asking the context", async () => {
  let calls = []
  let server = Server.make({
    ...config(~answer=async (_, _) => Ok("")),
    contexts: [
      Server.context(
        ~answers=[
          Server.answer(whoami, async (user, _) => {
            calls->Array.push(user)
            Ok(user)
          }),
        ],
        ~commands=Server.commands(shout, async (user, text) => {
          calls->Array.push(user)
          Ok(text)
        }),
      )->Server.actingAs(user => "acting " ++ user),
    ],
  })
  let page = await server->get("http://app/")
  equal(page.status, 303)
  /* The stamp of a visitor, from a server where a visitor sees a page. */
  let stamp = stampOf(
    await body(await Server.make(config(~answer=async (_, _) => Ok("")))->get("http://app/")),
  )
  let command = stamp =>
    `{"stamp":"${stamp}","context":"shouting","command":"hey","questions":[{"query":"whoami","input":"/"}]}`
  let response = await server->post("http://app/_command", command(stamp))
  equal(response.status, 401)
  equal((await body(response))->String.includes("notSignedIn"), true)
  equal(calls, [])

  let headers = dict{"x-user": "ada"}
  let page = await body(await server(request("http://app/", {"headers": headers})))
  let response = await server->post("http://app/_command", ~headers, command(stampOf(page)))
  equal(response.status, 200)
  equal(calls, ["acting ada", "acting ada", "acting ada"])
})

testAsync("the document loads the built files, whose address changes with them", async () => {
  let make = head => Server.make({...config(~answer=async (_, _) => Ok("<b>")), lang: "pt", ?head})
  let page = await body(
    await make(Some(`<link rel="icon" href="/assets/icon.svg">`))->get("http://app/"),
  )
  let has = text => equal((text, page->String.includes(text)), (text, true))
  has(`<html lang="pt">`)
  has("<title>&lt;b&gt;</title>")
  has(`href="/assets/icon.svg"`)
  /* There is no stylesheet yet. */
  equal(page->String.includes("stylesheet"), false)
  let address = page =>
    page
    ->String.match(/\/assets\/client\.js\?\w+/)
    ->Option.flatMap(found => found[0])
    ->Option.getOrThrow
    ->Option.getOrThrow

  let server = make(None)
  let cacheOf = async path => {
    let response = await server->get("http://app" ++ path)
    (response.status, response.headers->Web.Headers.get("cache-control"))
  }
  equal(await cacheOf(address(page)), (200, Some("public, max-age=31536000, immutable")))
  equal(await cacheOf("/assets/client.js?old"), (200, Some("no-cache")))
  writeFileSync(assets ++ "/client.css", "style")
  writeFileSync(assets ++ "/modules.json", "[]")
  equal((await cacheOf("/assets/modules.json"))->Pair.first, 404)
  equal((await cacheOf("/assets/../secret"))->Pair.first, 200)
  equal((await cacheOf("/assets/%2e%2e%2fsecret"))->Pair.first, 404)
  let later = await body(await make(None)->get("http://app/"))
  equal(later->String.includes(`rel="stylesheet" href="/assets/client.css?`), true)
  equal(address(later) == address(page), false)
})

test("a server without the browser's code says where it looked", () => {
  let message = messageOf(() =>
    Server.make({...config(~answer=async (_, _) => Ok("")), assets: "/nowhere"})
  )
  equal(message->String.startsWith("There is no client.js in /nowhere. Build"), true)
})

test("only a path of this site is followed", () => {
  equal(Web.ownPath("/notes?status=open"), "/notes?status=open")
  [
    "//evil.test",
    "https://evil.test",
    "/\\evil.test",
    "",
    "javascript:alert(1)",
    "@evil.test/",
  ]->Array.forEach(next => equal(Web.ownPath(next), "/"))
})
