/***
Runs a `Request => promise<Response>` function on Node's `http` server. This is
the only module of the kit that depends on it.
*/

/** Listens, and stops the process if it cannot. A body over `maxBytes` is
    refused with a 413. Port 0 picks a free one. */
let serve: (
  Web.Request.t => promise<Web.Response.t>,
  ~port: int,
  ~host: string,
  ~maxBytes: int,
  ~onListening: int => unit,
) => unit = %raw(`function (handle, port, host, maxBytes, onListening) {
  const readBody = async (incoming) => {
    const chunks = []
    let size = 0
    for await (const chunk of incoming) {
      size += chunk.length
      if (size > maxBytes) return undefined
      chunks.push(chunk)
    }
    return Buffer.concat(chunks)
  }
  const respond = async (incoming, outgoing) => {
    const hasBody = incoming.method !== "GET" && incoming.method !== "HEAD"
    const body = hasBody ? await readBody(incoming) : undefined
    if (hasBody && body === undefined) {
      outgoing.writeHead(413, { connection: "close" }).end("Too large.")
      return
    }
    const headers = new Headers()
    for (const [name, value] of Object.entries(incoming.headers)) {
      headers.set(name, Array.isArray(value) ? value.join(", ") : value)
    }
    const url = "http://" + (incoming.headers.host ?? "localhost") + incoming.url
    const response = await handle(new Request(url, { method: incoming.method, headers, body }))
    outgoing.writeHead(response.status, Object.fromEntries(response.headers))
    if (!response.body) {
      outgoing.end()
      return
    }
    const reader = response.body.getReader()
    outgoing.on("close", () => reader.cancel().catch(() => {}))
    outgoing.flushHeaders()
    for (;;) {
      const { done, value } = await reader.read()
      if (done || outgoing.destroyed) break
      if (!outgoing.write(value)) {
        await new Promise(resolve => { outgoing.once("drain", resolve); outgoing.once("close", resolve) })
      }
    }
    outgoing.end()
  }
  import("node:http").then(({ createServer }) => {
    const server = createServer((incoming, outgoing) => {
      respond(incoming, outgoing).catch(error => {
        console.error(error)
        if (!outgoing.headersSent) outgoing.writeHead(400)
        outgoing.end()
      })
    })
    server.on("error", error => { console.error(String(error)); process.exit(1) })
    server.listen(port, host, () => onListening(server.address().port))
  })
}`)
