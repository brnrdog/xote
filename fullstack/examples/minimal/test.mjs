/* Starts the example, and uses it by hand and in two browsers. */
import assert from "node:assert/strict";
import { request } from "node:http";
import { after, afterEach, test } from "node:test";
import { example, holdCommands, loadPlaywright, startServer, stopServers, until, watch, xoteWarnings } from "../../tests/harness.mjs";

const app = example(import.meta.dirname);
const chromium = loadPlaywright()?.chromium;
const inBrowser = { skip: chromium ? false : "`playwright` cannot be loaded" };
const browser = await chromium?.launch();
after(() => browser?.close());
afterEach(async () => {
  await stopServers();
  assert.deepEqual(xoteWarnings.splice(0), []);
});

test("what a visitor writes is on the page, and an empty text is refused", async () => {
  const { url } = await startServer({ app });
  const page = async () => (await fetch(url)).text();
  const stamp = (await page()).match(/"stamp":"([^"]+)"/)[1];
  const sign = async (command) => {
    const body = JSON.stringify({ stamp, context: "guestbook", command, questions: [] });
    return (await fetch(`${url}/_command`, { method: "POST", headers: { origin: url }, body })).json();
  };
  assert.deepEqual((await sign({ name: "Ada", text: " " })).result, { type: "refused", error: "textMissing" });
  assert.equal((await sign({ name: "Ada", text: "Hello <all>" })).result, "done");
  assert.match(await page(), /<li>.*Ada: Hello &lt;all&gt;.*<\/li>/);
});

/* What only a real socket shows. */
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

test("what one person signs, another one sees", inBrowser, async () => {
  const { url } = await startServer({ app });
  const pages = await Promise.all([1, 2].map(async () => browser.newPage()));
  for (const page of pages) {
    watch(page);
    await page.goto(url);
  }
  const [page, other] = pages;
  await page.getByLabel("Name").fill("Ada");
  await page.getByRole("button", { name: "Sign" }).click();
  await page.getByText("Write something.").waitFor();
  await page.getByLabel("Text").fill("Hello");
  await page.getByRole("button", { name: "Sign" }).click();
  for (const page of pages) await page.getByText("Ada: Hello").waitFor();
  await until(async () => (await page.getByLabel("Text").inputValue()) === "", "an empty field");

  const release = await holdCommands(page);
  await page.getByLabel("Text").fill("Again");
  await page.getByRole("button", { name: "Sign" }).click();
  await page.getByLabel("Text").fill("half ty");
  release();
  await page.getByText("Ada: Again").waitFor();
  assert.equal(await page.getByLabel("Text").inputValue(), "half ty");

  await other.reload();
  assert.deepEqual(await other.locator("li").allTextContents(), ["Ada: Hello", "Ada: Again"]);
});
