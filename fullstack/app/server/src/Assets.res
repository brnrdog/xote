/* The two files the browser loads. */

open KitServer

type t = {build: string, serve: string => Web.Response.t}

@module("node:fs") external readFileSync: (string, @as("utf8") _) => string = "readFileSync"

let load = directory => {
  let script = readFileSync(directory ++ "/client.js")
  let style = readFileSync(directory ++ "/app.css")
  let file = (contentType, content) =>
    Web.Response.make(
      content,
      {
        status: 200,
        headers: dict{
          "content-type": contentType,
          /* The address holds a hash of the script. */
          "cache-control": "public, max-age=31536000, immutable",
          "x-content-type-options": "nosniff",
        },
      },
    )
  {
    build: Server.hash(script ++ style),
    serve: path =>
      switch path {
      | "/assets/client.js" => file("text/javascript; charset=utf-8", script)
      | "/assets/app.css" => file("text/css; charset=utf-8", style)
      | _ => Web.text(~status=404, "No such file.")
      },
  }
}
