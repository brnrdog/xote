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
  /* Chromium itself reports a refused command, and a browser without a server. */
  assert.deepEqual(problems.filter((problem) => !/422|ERR_|network/i.test(problem)), []);
});

const open = async (name, password = "demo") => {
  const page = await browser.newPage();
  page.setDefaultTimeout(5000);
  watch(page, problems);
  await page.goto(server.url);
  await page.getByLabel("Name").fill(name);
  await page.getByLabel("Password").fill(password);
  await page.getByRole("button", { name: "Sign in" }).click();
  return page;
};
const button = (page, place, name) => page.locator("li", { hasText: place }).getByRole("button", { name });
const propose = async (page, place) => {
  await page.getByLabel("Propose a place").fill(place);
  await page.getByRole("button", { name: "Propose" }).click();
  await page.locator("li", { hasText: place }).waitFor();
};
/* What the page says: "Pizza 1", with a star for one's own vote. */
const places = (page) =>
  page.locator("li").evaluateAll((rows) =>
    rows.map((row) => {
      const text = (selector) => row.querySelector(selector).textContent;
      return `${text("strong")} ${parseInt(text(".count"))}${text(".mark") ? "*" : ""}`;
    }),
  );
/* What `Demo.res` adds. */
const demo = ["Noodle bar 0", "Taco truck 0"];
const shows = (page, expected) =>
  until(async () => (await places(page)).join() === expected.join(), `${expected.join() || "no places"}`);

test("a visitor is sent to the sign-in page, and learns nothing", async () => {
  const response = await fetch(server.url, { redirect: "manual" });
  assert.equal(response.status, 303);
  assert.match(response.headers.get("location"), /^\/sign-in/);
});

test("a wrong password signs nobody in", inBrowser, async () => {
  const page = await open("Ada", "wrong");
  await page.getByText("Name or password is wrong.").waitFor();
});

test("two people propose, vote and withdraw, and it is still there after a restart", inBrowser, async () => {
  const ada = await open("Ada");
  const ben = await open("ben");
  await shows(ada, demo);
  await button(ada, "Noodle bar", "Withdraw").click();
  await button(ben, "Taco truck", "Withdraw").click();
  await ada.getByText("Nobody has proposed a place yet.").waitFor();
  await propose(ada, "Pizza");
  await propose(ben, "Sushi");
  for (const page of [ada, ben]) await shows(page, ["Pizza 0", "Sushi 0"]);
  assert.equal(await button(ben, "Pizza", "Withdraw").isVisible(), false);

  await button(ada, "Pizza", "Vote").click();
  await shows(ben, ["Pizza 1", "Sushi 0"]);
  assert.equal(await button(ada, "Pizza", "Withdraw").isVisible(), true);
  await button(ben, "Pizza", "Vote").click();
  await shows(ada, ["Pizza 2*", "Sushi 0"]);
  await button(ada, "Pizza", "Withdraw").waitFor({ state: "hidden" });

  await button(ben, "Sushi", "Vote").click();
  await shows(ada, ["Pizza 1*", "Sushi 1"]);
  await shows(ben, ["Pizza 1", "Sushi 1*"]);

  await ben.getByLabel("Propose a place").fill("half typed");
  await button(ada, "Pizza", "Withdraw").click();
  for (const page of [ada, ben]) await page.locator("li", { hasText: "Pizza" }).waitFor({ state: "detached" });
  assert.equal(await ben.getByLabel("Propose a place").inputValue(), "half typed");

  await ada.getByLabel("Propose a place").fill("sushi");
  await ada.getByRole("button", { name: "Propose" }).click();
  await ada.getByText("Somebody has proposed that already.").waitFor();

  await server.stop();
  await startServer({ app, port: server.port, directory: server.directory });
  await ben.reload();
  await shows(ben, ["Sushi 1*"]);
});

test("every click shows before the server replies, and the last one counts", inBrowser, async () => {
  const ada = await open("Ada");
  await propose(ada, "Pizza");
  await propose(ada, "Sushi");
  const release = await holdCommands(ada);
  await button(ada, "Pizza", "Vote").click();
  assert.deepEqual(await places(ada), [...demo, "Pizza 1*", "Sushi 0"]);
  await button(ada, "Sushi", "Vote").click();
  assert.deepEqual(await places(ada), [...demo, "Pizza 0", "Sushi 1*"]);
  await button(ada, "Pizza", "Vote").click();
  assert.deepEqual(await places(ada), [...demo, "Pizza 1*", "Sushi 0"]);
  release();
  const cleo = await open("Cleo");
  await shows(cleo, [...demo, "Pizza 1", "Sushi 0"]);
  await shows(ada, [...demo, "Pizza 1*", "Sushi 0"]);
});

test("a vote for a place that was just withdrawn is taken back, with the reason", inBrowser, async () => {
  const ada = await open("Ada");
  const ben = await open("Ben");
  await propose(ada, "Pizza");
  const release = await holdCommands(ben);
  await button(ben, "Pizza", "Vote").click();
  await shows(ben, [...demo, "Pizza 1*"]);
  await button(ada, "Pizza", "Withdraw").click();
  await shows(ada, demo);
  release();
  await ben.getByText("That place is not in today's poll any more.").waitFor();
  await shows(ben, demo);
});

test("a place voted for and withdrawn at once goes, without a complaint", inBrowser, async () => {
  const ada = await open("Ada");
  await shows(ada, demo);
  /* The first command is slow, the second is not. */
  let sent = 0;
  await ada.route("**/_command", async (route) => {
    if (sent++ === 0) await new Promise((resolve) => setTimeout(resolve, 400));
    await route.continue();
  });
  await button(ada, "Noodle bar", "Vote").click();
  await button(ada, "Noodle bar", "Withdraw").click();
  await shows(ada, ["Taco truck 0"]);
  await until(() => sent === 2, "both commands");
  await ada.waitForTimeout(600);
  assert.deepEqual(await ada.locator(".outcome").allTextContents(), ["", ""]);
});
