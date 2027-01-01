/* Starts the app, and uses it by hand and in two browsers. */
import assert from "node:assert/strict";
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
  await until(async () => !(await page.getByLabel("Text").isEditable()), "a field that waits");
  release();
  await page.getByText("Ada: Again").waitFor();
  await until(async () => (await page.getByLabel("Text").inputValue()) === "", "an empty field again");
  assert.equal(await page.getByLabel("Name").inputValue(), "Ada");

  await other.reload();
  assert.deepEqual(await other.locator("li").allTextContents(), ["Ada: Hello", "Ada: Again"]);
});
