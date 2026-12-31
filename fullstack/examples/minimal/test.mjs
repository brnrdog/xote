/* Starts the example and signs the guestbook, as a browser would. */
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { resolve } from "node:path";
import { after, test } from "node:test";

let server;
after(() => server.kill());

test("what a visitor writes is on the page, and an empty text is refused", async () => {
  server = spawn(process.execPath, ["--no-warnings", "examples/minimal/server/src/Main.res.mjs"], {
    cwd: resolve(import.meta.dirname, "../.."),
    env: { ...process.env, PORT: "0" },
  });
  const printed = await new Promise((resolve) => server.stdout.once("data", resolve));
  const url = String(printed).match(/http:\S+/)[0];
  const page = async () => (await fetch(url)).text();
  const stamp = (await page()).match(/"stamp":"([^"]+)"/)[1];
  const sign = async (command) => {
    const body = JSON.stringify({ stamp, context: "guestbook", command, questions: [] });
    return (await fetch(`${url}/_command`, { method: "POST", headers: { origin: url }, body })).json();
  };
  assert.deepEqual((await sign({ name: "Ada", text: " " })).result, { refused: "textMissing" });
  assert.equal((await sign({ name: "Ada", text: "Hello <all>" })).result, "done");
  assert.match(await page(), /<li>.*Ada: Hello &lt;all&gt;.*<\/li>/);
});
