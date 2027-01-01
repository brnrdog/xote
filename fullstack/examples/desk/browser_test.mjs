import assert from "node:assert/strict";
import { join } from "node:path";
import { DatabaseSync } from "node:sqlite";
import { after, afterEach, before, beforeEach, test as nodeTest } from "node:test";
import { example, holdCommands, loadPlaywright, startServer, stopServers, until, watch, xoteWarnings } from "../../tests/harness.mjs";

const app = example(import.meta.dirname);
const chromium = loadPlaywright()?.chromium;
const test = (name, fn) => nodeTest(name, { skip: chromium ? false : "`playwright` cannot be loaded" }, fn);

let browser, server;

before(async () => (browser = await chromium?.launch()));
after(() => browser?.close());
/* Each test has a server of its own, with only the seeded data. */
beforeEach(async () => (server = await startServer({ app })));
afterEach(async () => {
  await stopServers();
  assert.deepEqual(xoteWarnings.splice(0), []);
});

/* A browser context of its own per person. Errors in its console are kept. */
const signIn = async (browser, url, name, path = "/tickets") => {
  const context = await browser.newContext();
  const page = await context.newPage();
  const problems = [];
  context.on("page", (page) => watch(page, problems));
  watch(page, problems);
  const domain = ["ada", "grace"].includes(name) ? "desk.test" : "example.test";
  await page.goto(`${url}/sign-in?next=${encodeURIComponent(path)}`);
  await page.getByLabel("Email").fill(`${name}@${domain}`);
  await page.getByLabel("Password").fill("demo");
  await page.getByRole("button", { name: "Sign in" }).click();
  await page.waitForURL(url + path);
  await page.waitForLoadState("load");
  return { page, context, problems };
};
const person = (name, path) => signIn(browser, server.url, name, path);
const chosen = (select) => select.locator("option:checked").textContent();
const assignee = (page) => page.locator("#assignee");
/* Holds the page's script until `release` is called. */
const holdScript = async (page) => {
  let release;
  const released = new Promise((resolve) => (release = resolve));
  await page.route("**/assets/client.js*", async (route) => {
    await released;
    await route.continue();
  });
  return release;
};

test("the page arrives rendered, and hydration keeps its elements", async () => {
  const { page, problems } = await person("ada", "/tickets/t1");
  const html = await (await page.request.get(`${server.url}/tickets/t1`)).text();
  assert.match(html, /<h1[^>]*>.*Cannot print invoices/);

  /* Marks the server's elements before the script runs. */
  const release = await holdScript(page);
  await page.reload({ waitUntil: "commit" });
  await page.getByLabel("Reply", { exact: true }).fill("typed early");
  await page.evaluate(() => {
    window.before = [".screen", "h1", "#reply", ".messages li"].map((s) => document.querySelector(s));
  });
  const streamed = page.waitForRequest("**/_live*");
  release();
  await streamed;
  const kept = await page.evaluate(() =>
    [".screen", "h1", "#reply", ".messages li"].map((s, i) => document.querySelector(s) === window.before[i]),
  );
  assert.deepEqual(kept, [true, true, true, true]);
  await page.getByRole("button", { name: "Send reply" }).click();
  await page.locator(".messages").getByText("typed early").waitFor();
  assert.deepEqual(problems, []);
});

test("assigning shows at once, is confirmed, and reaches another person's screen", async () => {
  const ada = await person("ada", "/tickets/t1");
  const carl = await person("carl", "/tickets/t1");
  const grace = await person("grace");
  const row = grace.page.locator(".tickets li", { hasText: "Cannot print invoices" });

  const release = await holdCommands(ada.page);
  await ada.page.getByRole("button", { name: "Assign to me" }).click();
  assert.equal(await assignee(ada.page).textContent(), "Ada");
  assert.equal(await assignee(carl.page).textContent(), "Nobody");
  release();

  await until(async () => (await assignee(carl.page).textContent()) === "Ada", "Carl's screen");
  await until(async () => (await row.textContent()).includes("assigned to Ada"), "Grace's list");
  assert.equal(await assignee(ada.page).textContent(), "Ada");
  assert.equal(await ada.page.getByRole("button", { name: "Assign to me" }).count(), 0);
  assert.equal(await carl.page.getByRole("button", { name: "Assign to me" }).count(), 0);
  for (const { problems, context } of [ada, carl, grace]) {
    assert.deepEqual(problems, []);
    await context.close();
  }
});

test("a refused assignment is taken back, with a message", async () => {
  const ada = await person("ada", "/tickets/t2");
  const grace = await person("grace", "/tickets/t2");
  /* Ada's screen does not hear of it: her stream is cut off. */
  await ada.page.route("**/_live*", (route) => route.abort());
  await ada.page.reload();
  const release = await holdCommands(ada.page);
  await ada.page.getByRole("button", { name: "Assign to me" }).click();
  assert.equal(await assignee(ada.page).textContent(), "Ada");
  await grace.page.getByRole("button", { name: "Close ticket" }).click();
  await until(async () => (await grace.page.locator("dd").first().textContent()) === "Closed", "closing");
  release();
  await ada.page.getByText("This ticket has been closed.").waitFor();
  assert.equal(await assignee(ada.page).textContent(), "Nobody");
  assert.equal(await ada.page.locator("dd").first().textContent(), "Closed");
  assert.equal(await ada.page.getByLabel("Reply", { exact: true }).isVisible(), false);
  await ada.context.close();
  await grace.context.close();
});

test("a push keeps typed text, focus and list rows", async () => {
  const ada = await person("ada", "/tickets/t3");
  const grace = await person("grace", "/tickets");
  const carl = await person("carl", "/tickets/t3");
  const reply = carl.page.getByLabel("Reply", { exact: true });
  await reply.click();
  await reply.pressSequentially("half a sen");
  const link = grace.page.getByRole("link", { name: "Cannot print invoices" });
  await link.focus();
  await link.evaluate((element) => (window.link = element));

  await ada.page.getByRole("button", { name: "Assign to me" }).click();
  await until(async () => (await assignee(carl.page).textContent()) === "Ada", "the push");
  await carl.page.keyboard.type("tence");
  assert.equal(await reply.inputValue(), "half a sentence");

  await grace.page.getByText("Password reset mail is late").waitFor();
  await until(
    async () => (await grace.page.locator(".tickets li").first().textContent()).includes("Password reset"),
    "the changed ticket to move to the top",
  );
  assert.equal(await grace.page.evaluate(() => document.activeElement === window.link), true);

  /* Validation is shared; then the reply is shown to the other person. */
  await reply.fill("  ");
  await carl.page.getByRole("button", { name: "Send reply" }).click();
  await carl.page.getByText("Write a reply first.").waitFor();
  await reply.fill("It arrived.");
  await carl.page.getByRole("button", { name: "Send reply" }).click();
  await ada.page.locator(".messages").getByText("It arrived.").waitFor();
  /* Ada may see it before Carl's own response is back, which clears the form. */
  await until(async () => (await reply.inputValue()) === "", "the form to clear");
  for (const { problems, context } of [ada, grace, carl]) {
    assert.deepEqual(problems, []);
    await context.close();
  }
});

test("links, filters and the back button change the screen without a page load", async () => {
  const { page, problems, context } = await person("ada");
  await page.evaluate(() => (window.samePage = true));
  await page.getByRole("link", { name: "Closed", exact: true }).click();
  await page.waitForURL("**/tickets?status=closed");
  await page.getByText("Thanks!").waitFor();
  await until(async () => (await page.getByText("Password reset").count()) === 0, "the filter");
  await page.getByText("Thanks!").click();
  await page.locator("h1", { hasText: "Thanks!" }).waitFor();
  assert.equal(await page.title(), "Thanks!");
  assert.equal(await page.evaluate(() => document.activeElement.className), "screen");
  await page.goBack();
  await page.locator("h1", { hasText: "Tickets" }).waitFor();
  await page.goForward();
  await page.locator("h1", { hasText: "Thanks!" }).waitFor();
  assert.equal(await page.evaluate(() => window.samePage), true);
  assert.deepEqual(problems, []);
  await context.close();
});

test("a ticket of somebody else is not found, by page load and by link", async () => {
  const { page, context } = await person("dora");
  assert.equal((await page.goto(`${server.url}/tickets/t1`)).status(), 404);
  await page.getByRole("heading", { name: "Not found" }).waitFor();
  await context.close();
});

test("signing out in one tab reloads the other", async () => {
  const { page, context } = await person("ada", "/tickets/t1");
  const other = await context.newPage();
  await other.goto(`${server.url}/tickets`);
  await other.getByRole("button", { name: "Sign out" }).click();
  await page.waitForURL("**/sign-in?next=%2Ftickets%2Ft1");
  await context.close();
});

test("signing out leads to a plain sign-in page", async () => {
  /* The news of it must not overtake the tab's own page load. */
  for (let i = 0; i < 5; i++) {
    const { page, context } = await person("ada", "/tickets/t1");
    await page.getByRole("button", { name: "Sign out" }).click();
    await page.getByLabel("Password").waitFor();
    await page.waitForLoadState("networkidle");
    assert.equal(page.url(), `${server.url}/sign-in`);
    await context.close();
  }
});

test("while the next screen loads, the old one stays and the page says so", async () => {
  const { page, problems, context } = await person("ada");
  let release;
  const released = new Promise((resolve) => (release = resolve));
  await page.route("**/_live*", async (route) => {
    await released;
    await route.continue();
  });
  await page.getByRole("link", { name: "Cannot print invoices" }).click();
  await page.getByRole("status").getByText("Loading…").waitFor();
  assert.equal(await page.locator("h1").textContent(), "Tickets");
  release();
  await page.locator("h1", { hasText: "Cannot print invoices" }).waitFor();
  assert.equal(await page.getByRole("status").textContent(), "");

  /* A place on the page is not another screen. */
  const reply = page.getByLabel("Reply", { exact: true });
  await reply.fill("half");
  await page.evaluate(() => (location.hash = "reply"));
  /* Long enough for a new screen to have arrived, if one were asked for. */
  await page.waitForTimeout(500);
  assert.equal(await reply.inputValue(), "half");
  assert.deepEqual(problems, []);
  await context.close();
});

test("a refused reply is explained and keeps its text", async () => {
  const carl = await person("carl", "/tickets/t3");
  const ada = await person("ada", "/tickets/t3");
  const reply = carl.page.getByLabel("Reply", { exact: true });
  const release = await holdCommands(carl.page);
  await reply.fill("One more thing");
  await carl.page.getByRole("button", { name: "Send reply" }).click();
  /* Nothing can be added while it is on its way, so nothing can be lost. */
  await reply.press("End");
  await reply.pressSequentially(", lost?");
  assert.equal(await reply.inputValue(), "One more thing");
  await ada.page.getByRole("button", { name: "Close ticket" }).click();
  await until(async () => (await carl.page.locator("dd").first().textContent()) === "Closed", "closing");
  release();
  await carl.page.getByText("This ticket has been closed.").waitFor();
  assert.equal(await reply.isVisible(), true);
  assert.equal(await reply.inputValue(), "One more thing");
  /* Ada wrote nothing: she has no use for the form. */
  assert.equal(await ada.page.getByLabel("Reply", { exact: true }).isVisible(), false);
  await carl.context.close();
  await ada.context.close();
});

test("after a deploy the page offers a reload and keeps what was typed", async () => {
  const { page, context } = await person("carl", "/tickets/t1");
  await page.route("**/_live*", (route) =>
    route.fulfill({ contentType: "text/event-stream", body: 'event: stale\ndata: "build"\n\n' }),
  );
  await page.reload();
  await page.getByRole("status").getByText("A new version is out.").waitFor();
  await page.getByLabel("Reply", { exact: true }).fill("draft");
  await page.unroute("**/_live*");
  const loaded = page.waitForEvent("load");
  await page.getByRole("link", { name: "Reload" }).click();
  await loaded;
  assert.equal(page.url(), `${server.url}/tickets/t1`);
  assert.equal(await page.getByRole("link", { name: "Reload" }).isVisible(), false);
  await context.close();
});

test("a restarted server is found again, and a click without one is explained", async () => {
  const { page, context } = await person("ada", "/tickets/t1");
  await server.stop();
  await page.getByText("The server cannot be reached").waitFor();
  await page.getByRole("button", { name: "Assign to me" }).click();
  await page.getByText("Your change may have been made").waitFor();
  assert.equal(await assignee(page).textContent(), "Nobody");
  await startServer({ app, port: server.port, directory: server.directory });
  await until(async () => (await page.getByRole("status").textContent()) === "", "the stream");
  await page.getByRole("button", { name: "Assign to me" }).click();
  await until(async () => (await page.getByRole("button", { name: "Assign to me" }).count()) === 0, "it");
  assert.equal(await assignee(page).textContent(), "Ada");
  await context.close();
});

test("a customer opens a ticket: checked while typing, once, and seen by an agent", async () => {
  const carl = await person("carl");
  const ada = await person("ada", "/tickets?assignee=unassigned");
  const { page } = carl;
  await page.getByRole("link", { name: "New ticket" }).click();
  await page.locator("h1", { hasText: "New ticket" }).waitFor();
  const subject = page.getByLabel("Subject");
  const send = page.getByRole("button", { name: "Open ticket" });
  assert.equal(await page.getByText("Give it a subject.").count(), 0);
  await send.click();
  await page.getByText("Give it a subject.").waitFor();
  assert.equal(await subject.getAttribute("aria-invalid"), "true");
  await subject.fill("Scanner is slow");
  await until(async () => (await subject.getAttribute("aria-invalid")) === "false", "the subject to be fine");
  await page.getByText("Describe the problem.").waitFor();
  await page.getByLabel("What is the problem?").fill("One page an hour.");
  await send.click();
  await page.waitForURL(/\/tickets\/[0-9a-f]{32}$/);
  await page.locator("h1", { hasText: "Scanner is slow" }).waitFor();
  await page.locator(".messages").getByText("One page an hour.").waitFor();
  await ada.page.getByRole("link", { name: "Scanner is slow" }).waitFor();
  for (const { problems, context } of [carl, ada]) {
    assert.deepEqual(problems, []);
    await context.close();
  }
});

test("text typed into the new-ticket form before the script runs is kept", async () => {
  const { page, context } = await person("carl");
  const release = await holdScript(page);
  await page.goto(`${server.url}/tickets/new`, { waitUntil: "commit" });
  await page.getByLabel("Subject").fill("Early bird");
  /* Nobody could receive the form yet. */
  assert.equal(await page.getByRole("button", { name: "Open ticket" }).isDisabled(), true);
  release();
  await page.getByRole("button", { name: "Open ticket" }).click();
  await page.getByText("Describe the problem.").waitFor();
  assert.equal(await page.getByText("Give it a subject.").count(), 0);
  assert.equal(await page.getByLabel("Subject").inputValue(), "Early bird");
  await context.close();
});

test("only customers open tickets", async () => {
  const { page, problems, context } = await person("ada", "/tickets/new");
  await page.getByText("Only customers open tickets.").waitFor();
  assert.equal(await page.getByRole("button", { name: "Open ticket" }).count(), 0);
  await page.getByRole("link", { name: "Go to the tickets" }).click();
  await page.locator("h1", { hasText: "Tickets" }).waitFor();
  assert.equal(await page.getByRole("link", { name: "New ticket" }).count(), 0);
  assert.deepEqual(problems, []);
  await context.close();
});

test("filters and search combine, live in the address, and work without a script", async () => {
  const { page, problems, context } = await person("ada");
  const subjects = () => page.locator(".tickets a").allTextContents();
  await page.evaluate(() => (window.samePage = true));
  await page.getByRole("link", { name: "Nobody" }).click();
  await page.waitForURL("**/tickets?assignee=unassigned");
  await page.getByRole("link", { name: "Closed", exact: true }).click();
  await page.waitForURL("**/tickets?status=closed&assignee=unassigned");
  await until(async () => (await subjects()).join() === "Thanks!", "one ticket");
  await page.getByLabel("Subject contains").fill("nothing like it");
  await page.getByLabel("Subject contains").press("Enter");
  await page.waitForURL("**/tickets?status=closed&assignee=unassigned&q=nothing%20like%20it");
  await page.getByText("No tickets match.").waitFor();
  assert.equal(await page.evaluate(() => window.samePage), true);
  await page.goBack();
  await page.getByRole("link", { name: "Thanks!" }).waitFor();
  assert.deepEqual(problems, []);

  const plain = await browser.newContext({ javaScriptEnabled: false, storageState: await context.storageState() });
  const still = await plain.newPage();
  await still.goto(`${server.url}/tickets?status=open`);
  await still.getByLabel("Subject contains").fill("WRONG");
  await still.getByRole("button", { name: "Search" }).click();
  await still.waitForURL("**/tickets?status=open&q=WRONG");
  assert.deepEqual(await still.locator(".tickets a").allTextContents(), ["Wrong address on my order"]);
  assert.equal(await still.getByLabel("Subject contains").inputValue(), "WRONG");
  await plain.close();
  await context.close();
});

test("an agent gives a ticket to another one, and the heading takes over from a button that goes", async () => {
  const { page, problems, context } = await person("ada", "/tickets/t1");
  const focused = () => page.evaluate(() => document.activeElement.textContent);
  await page.getByLabel("Assign to", { exact: true }).selectOption("Grace");
  await page.getByRole("button", { name: "Assign", exact: true }).click();
  assert.equal(await assignee(page).textContent(), "Grace");
  const mine = page.getByRole("button", { name: "Assign to me" });
  await mine.focus();
  await page.keyboard.press("Enter");
  await until(async () => (await assignee(page).textContent()) === "Ada", "Ada");
  assert.equal(await focused(), "Cannot print invoices");
  await page.getByRole("button", { name: "Close ticket" }).focus();
  await page.keyboard.press("Enter");
  await until(async () => (await page.locator("dd").first().textContent()) === "Closed", "closing");
  await until(async () => (await focused()) === "Cannot print invoices", "the heading's focus");
  assert.equal(await page.getByRole("button", { name: "Assign" }).count(), 0);
  assert.deepEqual(problems, []);
  await context.close();
});

test("commands of different buttons arrive in the order of the clicks", async () => {
  const { page, problems, context } = await person("ada", "/tickets/t1");
  const statuses = [];
  page.on("response", (response) => response.url().endsWith("/_command") && statuses.push(response.status()));
  let release;
  const released = new Promise((resolve) => (release = resolve));
  let sent = 0;
  await page.route("**/_command", async (route) => {
    if (sent++ === 0) await released;
    await route.continue();
  });
  await page.getByRole("button", { name: "Assign to me" }).click();
  await page.getByRole("button", { name: "Close ticket" }).click();
  /* Time for a command that does not wait its turn to go out. */
  await page.waitForTimeout(200);
  release();
  await until(async () => statuses.length === 2, "both commands");
  await until(async () => (await page.locator("dd").first().textContent()) === "Closed", "closing");
  assert.deepEqual(statuses, [200, 200]);
  assert.equal(await assignee(page).textContent(), "Ada");
  assert.deepEqual(problems, []);
  await context.close();
});

test("the keyboard keeps its place through every command, sent or refused", async () => {
  const { page, problems, context } = await person("ada", "/tickets/t1");
  const focused = () => page.evaluate(() => document.activeElement.textContent);
  /* Two frames: Chromium takes the focus off a hidden element late. */
  const frames = () => page.evaluate(() => new Promise((done) => requestAnimationFrame(() => requestAnimationFrame(done))));
  const press = async (name) => {
    await page.getByRole("button", { name, exact: true }).focus();
    await page.keyboard.press("Enter");
  };
  await press("Assign");
  await until(async () => (await assignee(page).textContent()) === "Grace", "Grace");
  await frames();
  assert.equal(await focused(), "Assign");
  /* The choices stay, so the one made cannot turn into another. */
  assert.equal(await chosen(page.getByLabel("Assign to", { exact: true })), "Grace");

  const release = await holdCommands(page);
  const reply = page.getByLabel("Reply", { exact: true });
  await reply.fill("On my way.");
  await press("Send reply");
  await frames();
  assert.equal(await focused(), "Send reply");
  release();
  await until(async () => (await reply.inputValue()) === "", "the form to clear");
  assert.equal(await focused(), "Send reply");
  assert.deepEqual(problems, []);
  await context.close();
});

test("a second assignment shows at once, and is sent after the first", async () => {
  const { page, context } = await person("ada", "/tickets/t1");
  const release = await holdCommands(page);
  const sent = [];
  page.on("request", (request) => request.url().endsWith("/_command") && sent.push(JSON.parse(request.postData()).command.action.agentId));
  const assign = page.getByRole("button", { name: "Assign", exact: true });
  await page.getByRole("button", { name: "Assign to me" }).click();
  assert.equal(await assign.getAttribute("aria-busy"), "true");
  await assign.click();
  await assign.click();
  assert.equal(await assignee(page).textContent(), "Grace");
  assert.deepEqual(sent, ["ada"]);
  release();
  await until(async () => (await assign.getAttribute("aria-busy")) === "false", "both");
  assert.deepEqual(sent, ["ada", "grace"]);
  assert.equal(await assignee(page).textContent(), "Grace");
  await context.close();
});

test("a command that finishes later leaves the person where they went", async () => {
  const { page, problems, context } = await person("carl", "/tickets/new");
  await page.getByLabel("Subject").fill("Late one");
  await page.getByLabel("What is the problem?").fill("Slow line.");
  const release = await holdCommands(page);
  const settled = page.waitForResponse("**/_command");
  await page.getByRole("button", { name: "Open ticket" }).click();
  await page.getByRole("link", { name: "Support desk" }).click();
  await page.getByRole("link", { name: "Cannot print invoices" }).click();
  const reply = page.getByLabel("Reply", { exact: true });
  await reply.fill("half a sentence");
  release();
  await (await settled).finished();
  /* Long enough for a wrong turn to show. */
  await page.waitForTimeout(300);
  assert.equal(page.url(), `${server.url}/tickets/t1`);
  assert.equal(await reply.inputValue(), "half a sentence");
  await page.getByRole("link", { name: "Support desk" }).click();
  await page.getByRole("link", { name: "Late one" }).waitFor();
  assert.deepEqual(problems, []);
  await context.close();
});

test("a reply that finished while its writer was leaving is not left to be sent again", async () => {
  const { page, problems, context } = await person("carl", "/tickets/t1");
  const reply = page.getByLabel("Reply", { exact: true });
  await reply.fill("Only once.");
  await page.route("**/_live*", () => {});
  const release = await holdCommands(page);
  await page.getByRole("button", { name: "Send reply" }).click();
  await page.getByRole("link", { name: "Support desk" }).click();
  await page.getByRole("status").getByText("Loading…").waitFor();
  const settled = page.waitForResponse("**/_command");
  release();
  await (await settled).finished();
  await page.goBack();
  await until(async () => (await reply.inputValue()) === "", "the field to be empty");
  assert.deepEqual(problems, []);
  await context.close();
});

test("going back before the next screen arrives keeps what was typed", async () => {
  const { page, problems, context } = await person("carl", "/tickets/t1");
  const reply = page.getByLabel("Reply", { exact: true });
  await reply.fill("half a sentence");
  await page.route("**/_live*", () => {});
  await page.getByRole("link", { name: "Support desk" }).click();
  await page.getByRole("status").getByText("Loading…").waitFor();
  await page.goBack();
  await until(async () => (await page.getByRole("status").textContent()) === "", "the page to settle");
  await page.waitForTimeout(300);
  assert.equal(await reply.inputValue(), "half a sentence");
  assert.deepEqual(problems, []);
  await context.close();
});

test("before the script runs no button can lose what was typed", async () => {
  const { page, context } = await person("ada", "/tickets/t1");
  const release = await holdScript(page);
  await page.goto(`${server.url}/tickets/t1`, { waitUntil: "commit" });
  await page.getByLabel("Reply", { exact: true }).fill("draft");
  const sending = page.locator("main button");
  assert.ok((await sending.count()) >= 2);
  for (const button of await sending.all()) assert.equal(await button.isDisabled(), true, await button.textContent());
  release();
  for (const button of await sending.all()) await until(() => button.isEnabled(), "the button to be on");
  assert.equal(await page.getByLabel("Reply", { exact: true }).inputValue(), "draft");
  await context.close();
});

test("two messages of one person at the same moment are both shown", async () => {
  const db = new DatabaseSync(join(server.directory, "data/desk.sqlite"));
  db.exec("INSERT INTO messages SELECT ticket_id, 1, author_id, author_name, at, 'twin' FROM messages WHERE ticket_id = 't1'");
  db.close();
  const { page, context } = await person("carl", "/tickets/t1");
  await page.getByRole("link", { name: "Support desk" }).click();
  await page.getByRole("link", { name: "Cannot print invoices" }).click();
  await page.locator(".messages .text", { hasText: "twin" }).waitFor();
  assert.deepEqual(await page.locator(".messages .text").allTextContents(), ["The print button does nothing.", "twin"]);
  await context.close();
});

test("nothing is wider than a screen of 320 pixels", async () => {
  const { page, context } = await person("carl");
  await page.setViewportSize({ width: 320, height: 640 });
  for (const path of ["/tickets", "/tickets/new", "/tickets/t3", "/nope"]) {
    await page.goto(server.url + path);
    assert.equal(await page.evaluate(() => document.documentElement.scrollWidth), 320, path);
  }
  await context.close();
});

test("a customer picks a priority, an agent changes it, and the list is filtered by it", async () => {
  const carl = await person("carl", "/tickets/new");
  const ada = await person("ada", "/tickets?priority=high");
  const priority = (page) => page.locator("#priority");
  assert.equal(await chosen(carl.page.getByLabel("Priority")), "Normal");
  await carl.page.getByLabel("Subject").fill("Smoke in the office");
  await carl.page.getByLabel("What is the problem?").fill("A lot of it.");
  await carl.page.getByLabel("Priority").selectOption("High");
  await carl.page.getByRole("button", { name: "Open ticket" }).click();
  await carl.page.locator("h1", { hasText: "Smoke in the office" }).waitFor();
  assert.equal(await priority(carl.page).textContent(), "High");
  assert.equal(await carl.page.getByLabel("Change priority to").isVisible(), false);

  const row = ada.page.locator(".tickets li", { hasText: "Smoke in the office" });
  await row.getByText("High priority").waitFor();
  await row.getByRole("link").click();
  const choice = ada.page.getByLabel("Change priority to");
  const change = ada.page.getByRole("button", { name: "Change" });
  assert.equal(await chosen(choice), "High");
  await change.click();
  await ada.page.getByText("The ticket already has that priority.").waitFor();
  await choice.selectOption("Low");
  const release = await holdCommands(ada.page);
  await change.click();
  assert.equal(await priority(ada.page).textContent(), "Low");
  assert.equal(await priority(carl.page).textContent(), "High");
  release();
  await until(async () => (await priority(carl.page).textContent()) === "Low", "Carl's screen");

  await ada.page.getByRole("link", { name: "Support desk" }).click();
  await ada.page.getByRole("link", { name: "Low", exact: true }).click();
  await ada.page.waitForURL("**/tickets?priority=low");
  await until(async () => (await ada.page.locator(".tickets a").allTextContents()).join() === "Smoke in the office,Thanks!", "the filter");
  await ada.page.getByRole("link", { name: "Open", exact: true }).click();
  await ada.page.waitForURL("**/tickets?status=open&priority=low");
  await until(async () => (await row.count()) === 1 && (await ada.page.locator(".tickets li").count()) === 1, "both filters");
  assert.deepEqual(carl.problems, []);
  /* The browser itself reports the refusal above. */
  assert.deepEqual(ada.problems.filter((problem) => !problem.includes("422")), []);
  await carl.context.close();
  await ada.context.close();
});

test("searching works on a page that was just loaded, whatever the filters", async () => {
  const { page, context } = await person("ada");
  for (const [search, found] of [["", "?q=late"], ["?priority=normal", "?priority=normal&q=late"], ["?status=open&priority=normal", "?status=open&priority=normal&q=late"]]) {
    const streamed = page.waitForRequest("**/_live*");
    await page.goto(`${server.url}/tickets${search}`);
    await streamed;
    await page.getByLabel("Subject contains").fill("late");
    await page.getByLabel("Subject contains").press("Enter");
    await page.waitForURL(`**/tickets${found}`);
    await page.getByRole("link", { name: "Password reset mail is late" }).waitFor();
  }
  await context.close();
});

test("a priority chosen before the script runs is kept", async () => {
  const { page, context } = await person("carl");
  const release = await holdScript(page);
  await page.goto(`${server.url}/tickets/new`, { waitUntil: "commit" });
  await page.getByLabel("Priority").selectOption("Low");
  release();
  await page.getByLabel("Subject").fill("Early choice");
  await page.getByLabel("What is the problem?").fill("Not urgent.");
  await page.getByRole("button", { name: "Open ticket" }).click();
  await page.locator("h1", { hasText: "Early choice" }).waitFor();
  assert.equal(await page.locator("#priority").textContent(), "Low");
  await context.close();
});

test("a real deploy: a new bundle behind the same address", async () => {
  const { page, context } = await person("carl", "/tickets/t1");
  const other = await context.newPage();
  await other.goto(`${server.url}/tickets`);
  await page.getByLabel("Reply", { exact: true }).fill("draft");
  await server.stop();
  await startServer({ app, port: server.port, directory: server.directory, changedBundle: true });
  for (const open of [page, other]) await open.getByText("A new version is out.").waitFor();
  assert.equal(await page.getByLabel("Reply", { exact: true }).inputValue(), "draft");
  /* A command from the old version is not carried out, and says so. */
  await page.getByRole("button", { name: "Send reply" }).click();
  await page.getByText("This page is out of date.").waitFor();
  assert.equal(await page.locator(".messages li").count(), 1);
  await page.getByRole("link", { name: "Reload" }).click();
  await page.waitForFunction(() => window.version === "next");
  /* In the other tab a link leads to the new version by itself. */
  await other.getByRole("link", { name: "Cannot print invoices" }).click();
  await other.waitForFunction(() => window.version === "next");
  await other.locator("h1", { hasText: "Cannot print invoices" }).waitFor();
  await context.close();
});
