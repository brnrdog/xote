import assert from "node:assert/strict";
import { after, before, test } from "node:test";
import { loadPlaywright, signIn, startServer, stopServers } from "./harness.mjs";

let browser, server;

before(async () => {
  server = await startServer();
  browser = await loadPlaywright().chromium.launch();
});
after(async () => {
  await browser?.close();
  await stopServers();
});

const person = (name, path) => signIn(browser, server.url, name, path);
const assignee = (page) => page.locator("#assignee");
const until = async (check, what) => {
  for (let i = 0; i < 100; i++) {
    if (await check()) return;
    await new Promise((resolve) => setTimeout(resolve, 50));
  }
  assert.fail(`Waited 5 s for: ${what}`);
};
/* Holds the sender's command until `release` is called. */
const holdCommands = async (page) => {
  let release;
  const released = new Promise((resolve) => (release = resolve));
  await page.route("**/_command", async (route) => {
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
  let release;
  const released = new Promise((resolve) => (release = resolve));
  await page.route("**/assets/client.js*", async (route) => {
    await released;
    await route.continue();
  });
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
  const own = await startServer();
  const { page, context } = await signIn(browser, own.url, "ada", "/tickets/t1");
  await own.stop();
  await page.getByText("The server cannot be reached").waitFor();
  await page.getByRole("button", { name: "Assign to me" }).click();
  await page.getByText("Your change may have been made").waitFor();
  assert.equal(await assignee(page).textContent(), "Nobody");
  const again = await startServer({ port: own.port, directory: own.directory });
  await until(async () => (await page.getByRole("status").textContent()) === "", "the stream");
  await page.getByRole("button", { name: "Assign to me" }).click();
  await until(async () => (await page.getByRole("button", { name: "Assign to me" }).count()) === 0, "it");
  assert.equal(await assignee(page).textContent(), "Ada");
  await context.close();
  await again.remove();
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
  let release;
  const released = new Promise((resolve) => (release = resolve));
  await page.route("**/assets/client.js*", async (route) => {
    await released;
    await route.continue();
  });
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
  const own = await startServer();
  const { page, problems, context } = await signIn(browser, own.url, "ada");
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
  await still.goto(`${own.url}/tickets?status=open`);
  await still.getByLabel("Subject contains").fill("WRONG");
  await still.getByRole("button", { name: "Search" }).click();
  await still.waitForURL("**/tickets?status=open&q=WRONG");
  assert.deepEqual(await still.locator(".tickets a").allTextContents(), ["Wrong address on my order"]);
  assert.equal(await still.getByLabel("Subject contains").inputValue(), "WRONG");
  await plain.close();
  await context.close();
  await own.remove();
});

test("an agent gives a ticket to another one, and focus is never lost", async () => {
  const own = await startServer();
  const { page, problems, context } = await signIn(browser, own.url, "ada", "/tickets/t1");
  const focused = () => page.evaluate(() => document.activeElement.textContent);
  await page.getByLabel("Assign to", { exact: true }).selectOption("Grace");
  /* A second command waits its turn: nothing is sent while one is on its way. */
  const settled = page.waitForResponse("**/_command");
  await page.getByRole("button", { name: "Assign", exact: true }).click();
  assert.equal(await assignee(page).textContent(), "Grace");
  await (await settled).finished();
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
  await own.remove();
});

test("a real deploy: a new bundle behind the same address", async () => {
  const own = await startServer();
  const { page, context } = await signIn(browser, own.url, "carl", "/tickets/t1");
  const other = await context.newPage();
  await other.goto(`${own.url}/tickets`);
  await page.getByLabel("Reply", { exact: true }).fill("draft");
  await own.stop();
  const next = await startServer({ port: own.port, directory: own.directory, changedBundle: true });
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
  await next.remove();
});
