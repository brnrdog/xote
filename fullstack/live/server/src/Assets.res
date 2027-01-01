/***
The files the browser loads, read once when the server starts. Internal to Xote Live: an app names the directory in `Server.config`.
*/

type t = {
  /** Changes when any of the files does. */
  build: string,
  hasStyle: bool,
  serve: Web.Request.t => Web.Response.t,
}

type buffer
@module("node:fs") external readFileSync: string => buffer = "readFileSync"
@module("node:fs") external readdirSync: string => array<string> = "readdirSync"
@module("node:fs") external existsSync: string => bool = "existsSync"
@module("node:path") external resolve: string => string = "resolve"
@new @scope("globalThis")
external respond: (buffer, Web.Response.options) => Web.Response.t = "Response"

let path = "/assets/"
let script = "client.js"
let style = "client.css"

/* A file of another type is not served. */
let typeOf = name =>
  switch name->String.split(".")->Array.at(-1) {
  | Some("js") => Some("text/javascript; charset=utf-8")
  | Some("css") => Some("text/css; charset=utf-8")
  | Some("svg") => Some("image/svg+xml")
  | Some("png") => Some("image/png")
  | Some("jpg") => Some("image/jpeg")
  | Some("webp") => Some("image/webp")
  | Some("ico") => Some("image/x-icon")
  | Some("woff2") => Some("font/woff2")
  | _ => None
  }

let load = directory => {
  let directory = resolve(directory)
  if !existsSync(`${directory}/${script}`) {
    JsError.throwWithMessage(
      `There is no ${script} in ${directory}. Build the browser's code first. The \`assets\` of Server.config are looked up from the directory the server is started in.`,
    )
  }
  let files =
    readdirSync(directory)
    ->Array.toSorted(String.compare)
    ->Array.filterMap(name =>
      typeOf(name)->Option.map(contentType => (
        name,
        (contentType, readFileSync(`${directory}/${name}`)),
      ))
    )
  let all = Hash.createHash("sha256")
  files->Array.forEach(((name, (_, content))) =>
    all->Hash.update(name)->Hash.update(content)->ignore
  )
  let build = all->Hash.digest
  let byName = Map.fromArray(files)
  {
    build,
    hasStyle: byName->Map.has(style),
    serve: request => {
      let {pathname, search} = Web.url(request)
      switch byName->Map.get(pathname->String.slice(~start=String.length(path))) {
      | None => Web.text(~status=404, "No such file.")
      | Some((contentType, content)) =>
        /* An address that names the build never gets other content. */
        let cacheControl =
          search == "?" ++ build ? "public, max-age=31536000, immutable" : "no-cache"
        respond(
          content,
          {
            status: 200,
            headers: dict{
              "content-type": contentType,
              "cache-control": cacheControl,
              "x-content-type-options": "nosniff",
            },
          },
        )
      }
    },
  }
}
