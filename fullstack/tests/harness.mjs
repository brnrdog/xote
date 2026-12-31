/* Starts the real server on a free port with a database of its own, and gives
   browser tests a page per person. */
import { spawn } from "node:child_process";
import { appendFileSync, cpSync, mkdtempSync, rmSync } from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { join, relative, resolve } from "node:path";

const root = resolve(import.meta.dirname, "..");

export const loadPlaywright = () => {
  try {
    return createRequire(import.meta.url)("playwright");
  } catch {
    return undefined;
  }
};

/* A test that fails does not get to stop its own servers, and a server that
   still runs would keep the test process alive. Call this at the end. */
const running = new Set();
export const stopServers = () => Promise.all([...running].map((server) => server.remove()));

const supportDesk = { main: "app/server/src/Main.res.mjs", bundle: "app/ui/dist" };
/* The app in a directory like `examples/minimal`. */
export const example = (directory) => ({
  main: join(relative(root, directory), "server/src/Main.res.mjs"),
  bundle: join(relative(root, directory), "shared/dist"),
});

export const startServer = async ({ port = 0, host = "127.0.0.1", directory = mkdtempSync(join(tmpdir(), "desk-")), changedBundle = false, app = supportDesk } = {}) => {
  /* The server looks for its files from where it is started: the bundle, and
     `data`, which is made there. */
  const bundle = join(directory, app.bundle);
  cpSync(join(root, app.bundle), bundle, { recursive: true });
  if (changedBundle) appendFileSync(join(bundle, "client.js"), '\nwindow.version = "next";');
  const child = spawn(process.execPath, ["--no-warnings", join(root, app.main)], {
    cwd: directory,
    env: { ...process.env, PORT: String(port), HOST: host },
  });
  let output = "";
  child.stderr.on("data", (chunk) => (output += chunk));
  const url = await new Promise((resolve, reject) => {
    child.stdout.on("data", (chunk) => {
      output += chunk;
      const found = output.match(/Listening on (\S+)/);
      if (found) resolve(found[1]);
    });
    child.on("exit", () => reject(new Error(`The server stopped:\n${output}`)));
  });
  const stop = () =>
    new Promise((resolve) => {
      if (child.exitCode !== null || child.signalCode !== null) return resolve();
      child.on("exit", resolve);
      child.kill("SIGKILL");
    });
  const server = {
    url,
    port: Number(url.split(":").at(-1)),
    directory,
    errors: () => output,
    stop,
    remove: async () => {
      running.delete(server);
      await stop();
      rmSync(directory, { recursive: true, force: true });
    },
  };
  running.add(server);
  return server;
};

/* What Xote warned about in any page, such as an element that hydration did not
   find. No test may leave one. */
export const xoteWarnings = [];

export const until = async (check, what) => {
  for (let i = 0; i < 100; i++) {
    if (await check()) return;
    await new Promise((resolve) => setTimeout(resolve, 50));
  }
  throw new Error(`Waited 5 s for: ${what}`);
};
/* Holds the sender's command until `release` is called. */
export const holdCommands = async (page) => {
  let release;
  const released = new Promise((resolve) => (release = resolve));
  await page.route("**/_command", async (route) => {
    await released;
    await route.continue();
  });
  return release;
};

/* Notes what goes wrong in a page. The result has the errors of its console. */
export const watch = (page, problems = []) => {
  page.on("console", (message) => {
    if (message.type() === "error") problems.push(message.text());
    if (message.text().includes("[Xote")) xoteWarnings.push(`${page.url()}: ${message.text()}`);
  });
  page.on("pageerror", (error) => problems.push(String(error)));
  return problems;
};

/* A browser context of its own per person. Errors in its console are kept. */
export const signIn = async (browser, url, name, path = "/tickets") => {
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
