/* The whole app: a server of its own for each test, and a browser per person. */
import assert from "node:assert/strict";
import { after, afterEach, beforeEach, test } from "node:test";
import { example, holdCommands, loadPlaywright, startServer, stopServers, until, watch, xoteWarnings } from "../../tests/harness.mjs";

const app = example(import.meta.dirname);
const chromium = loadPlaywright()?.chromium;
const inBrowser = { skip: chromium ? false : "`playwright` cannot be loaded" };

const browser = await chromium?.launch();
let server, problems;
after(() => browser?.close());
beforeEach(async () => {
  problems = [];
  server = await startServer({ app });
});
afterEach(async () => {
  await stopServers();
  assert.deepEqual(xoteWarnings.splice(0), []);
  /* Chromium itself reports a browser without a server. */
  assert.deepEqual(problems.filter((problem) => !/ERR_|network/i.test(problem)), []);
});

const join = async (name) => {
  const page = await browser.newPage();
  page.setDefaultTimeout(5000);
  watch(page, problems);
  await page.goto(server.url);
  await page.getByLabel("Your name").fill(name);
  await page.getByRole("button", { name: "Join" }).click();
  await page.getByRole("log").waitFor();
  return page;
};
const field = (page) => page.getByRole("textbox");
const write = async (page, text) => {
  await field(page).fill(text);
  await field(page).press("Enter");
};
const texts = (page) => page.locator(".message p").allTextContents();
/* The last messages, whatever was there before. */
const endsWith = (page, expected) =>
  until(async () => (await texts(page)).slice(-expected.length).join() === expected.join(), expected.join());
const isSettled = (page) => until(async () => !(await page.getByRole("log").textContent()).includes("sending…"), "sent");
/* The list is laid out in reverse: its end is at 0. */
const fromTheEnd = (page) => page.getByRole("log").evaluate((log) => Math.abs(Math.round(log.scrollTop)));
const topOf = async (page, text) => (await page.getByText(text, { exact: true }).boundingBox()).y;

/* As the page does it, but quicker than writing. */
const post = async (page, room, messages) =>
  page.evaluate(
    async ([room, messages]) => {
      const { stamp } = JSON.parse(document.querySelector('script[type="application/json"]').textContent);
      for (const text of messages) {
        const command = { id: crypto.randomUUID(), room, text };
        await fetch("/_command", {
          method: "POST",
          headers: { "content-type": "application/json" },
          body: JSON.stringify({ stamp, context: "chat", command, questions: [] }),
        });
      }
    },
    [room, messages],
  );
const numbered = (from, to) => Array.from({ length: to - from + 1 }, (_, i) => `number ${from + i}`);

test("a visitor has to give a name", async () => {
  const response = await fetch(`${server.url}/general`, { redirect: "manual" });
  assert.equal(response.status, 303);
  assert.equal(response.headers.get("location"), "/join");
  const join = (name) =>
    fetch(`${server.url}/join`, {
      method: "POST",
      redirect: "manual",
      headers: { origin: server.url, "content-type": "application/x-www-form-urlencoded" },
      body: new URLSearchParams({ name }),
    });
  assert.equal((await join("  ")).headers.get("location"), "/join?failed=1");
  const joined = await join("Zoë <b>");
  const page = await fetch(`${server.url}/general`, { headers: { cookie: joined.headers.getSetCookie()[0].split(";")[0] } });
  assert.match(await page.text(), /Zoë &lt;b&gt;/);
});

test("three people talk, each room by itself, and it is still there after a restart", inBrowser, async () => {
  const [ada, ben, cleo] = [await join("Ada"), await join("Ben"), await join("Cleo")];
  await cleo.getByRole("link", { name: "#random" }).click();
  await cleo.getByRole("heading", { name: "#random" }).waitFor();

  await write(ada, "Hello Ben");
  await endsWith(ben, ["Hello Ben"]);
  await field(ada).fill("half typed");
  await write(ben, "Hello Ada");
  await endsWith(ada, ["Hello Ben", "Hello Ada"]);
  assert.equal(await field(ada).inputValue(), "half typed");
  assert.equal(await ada.locator(".mine").count(), 2, "one is by the Ada of the example data, who is the same person");
  assert.equal(await field(ben).evaluate((field) => field === document.activeElement), true);

  await write(cleo, "Quiet in here");
  await endsWith(cleo, ["Has anybody watered the plants?", "Quiet in here"]);
  await ben.getByRole("link", { name: "#random" }).click();
  await endsWith(ben, ["Has anybody watered the plants?", "Quiet in here"]);
  assert.equal((await texts(ada)).includes("Quiet in here"), false);

  await server.stop();
  await startServer({ app, port: server.port, directory: server.directory });
  await ben.reload();
  await endsWith(ben, ["Has anybody watered the plants?", "Quiet in here"]);
  await isSettled(ben);
});

test("messages show at once, and arrive in the order they were written", inBrowser, async () => {
  const [ada, ben] = [await join("Ada"), await join("Ben")];
  const release = await holdCommands(ada);
  for (const text of ["one", "two", "two", "three"]) await write(ada, text);
  assert.deepEqual((await texts(ada)).slice(-4), ["one", "two", "two", "three"]);
  assert.equal(await ada.getByText("sending…").count(), 4);
  await write(ben, "meanwhile");
  await endsWith(ada, ["meanwhile", "one", "two", "two", "three"]);
  release();
  await isSettled(ada);
  for (const page of [ada, ben]) await endsWith(page, ["meanwhile", "one", "two", "two", "three"]);
});

test("without a server, messages are taken back and their text is not lost", inBrowser, async () => {
  const ada = await join("Ada");
  await write(ada, "this one is there");
  await isSettled(ada);
  const release = await holdCommands(ada);
  await write(ada, "this one");
  await write(ada, "and this one");
  await field(ada).fill("half typed");
  await server.stop();
  release();
  await ada.getByText("The server did not reply.").waitFor();
  await endsWith(ada, ["this one is there"]);
  assert.equal(await field(ada).inputValue(), "this one and this one half typed");

  await startServer({ app, port: server.port, directory: server.directory });
  await ada.getByText("The server cannot be reached.").waitFor({ state: "hidden" });
  await field(ada).press("Enter");
  await isSettled(ada);
  await endsWith(ada, ["this one is there", "this one and this one half typed"]);
});

test("a message whose reply was lost is not offered again, and too long a text is refused with a reason", inBrowser, async () => {
  const ada = await join("Ada");
  let commands = 0;
  await ada.route("**/_command", async (route) => {
    commands++;
    await route.fetch();
    await isSettled(ada);
    await route.abort();
  });
  await write(ada, "it got there");
  await ada.getByText("The server did not reply.").waitFor();
  assert.equal(await field(ada).inputValue(), "");
  await endsWith(ada, ["it got there"]);

  /* As when several messages come back into the field at once. */
  await field(ada).evaluate((field) => {
    field.value = "x".repeat(501);
    field.dispatchEvent(new Event("input"));
  });
  await field(ada).press("Enter");
  await ada.getByText("Keep it under 501 characters.").waitFor();
  assert.equal(commands, 1);
  assert.equal((await field(ada).inputValue()).length, 501);
});

test("the list stays at the end, unless somebody reads older messages", inBrowser, async () => {
  const [ada, ben] = [await join("Ada"), await join("Ben")];
  await post(ben, "general", numbered(1, 70));
  await endsWith(ada, numbered(60, 70));
  assert.equal(await fromTheEnd(ada), 0);
  assert.equal((await texts(ada)).length, 50);

  await ada.getByText("number 40", { exact: true }).scrollIntoViewIfNeeded();
  const before = await topOf(ada, "number 40");
  await write(ben, "number 71");
  await endsWith(ada, ["number 71"]);
  assert.ok(Math.abs((await topOf(ada, "number 40")) - before) <= 1, "what is read does not move");
  await write(ada, "number 72");
  await until(async () => (await fromTheEnd(ada)) === 0, "one's own message is in sight");
  await isSettled(ada);
});

test("older messages are one link away, and the place is kept", inBrowser, async () => {
  const ada = await join("Ada");
  await post(ada, "general", numbered(1, 130));
  await endsWith(ada, ["number 130"]);
  await ada.getByRole("link", { name: "Show older" }).click();
  await until(async () => (await texts(ada)).length === 100, "a hundred messages");
  assert.match(ada.url(), /\/general\?show=100$/);
  const log = await ada.getByRole("log").boundingBox();
  const wasFirst = await topOf(ada, "number 81");
  assert.ok(wasFirst >= log.y && wasFirst < log.y + 60, "the one that was the first is on top");
  await ada.getByRole("link", { name: "Show older" }).click();
  await until(async () => (await texts(ada)).length === 132, "all of them");
  assert.equal(await ada.getByRole("link", { name: "Show older" }).isVisible(), false);
});
