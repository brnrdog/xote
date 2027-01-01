/* What only a real socket shows, with the smallest example. */
import assert from "node:assert/strict";
import { request } from "node:http";
import { join } from "node:path";
import { afterEach, test } from "node:test";
import { example, startServer, stopServers } from "./harness.mjs";

const app = example(join(import.meta.dirname, "../examples/minimal"));
afterEach(stopServers);

test("an empty HOST listens on this machine only, and what cannot be read is a 4xx", async () => {
  const server = await startServer({ app, host: "" });
  assert.match(server.url, /^http:\/\/127\.0\.0\.1:\d+$/);
  const send = (options, body = "") =>
    new Promise((resolve, reject) => {
      const sent = request(server.url, options, (response) => resolve(response.resume().statusCode));
      sent.on("error", reject);
      sent.end(body);
    });
  assert.equal(await send({ headers: { host: "%" } }), 400);
  assert.equal(await send({ method: "TRACE" }), 400);
  assert.equal(server.errors().includes("Error"), false, server.errors());

  const post = { method: "POST", path: "/_command", headers: { origin: server.url } };
  assert.equal(await send(post, "x".repeat(1_000_000)), 400);
  assert.equal(await send(post, "x".repeat(1_000_001)), 413);
  /* Without a `log`, a fault goes to stderr. The first of the two was one. */
  assert.match(server.errors(), /^\[[0-9a-f]{8}\] A command's request does not decode/m);
});

test("a PORT that is no number stops the server, and says so", async () => {
  await assert.rejects(startServer({ app, port: "80a" }), /PORT has to be a number\. It is "80a"/);
});
