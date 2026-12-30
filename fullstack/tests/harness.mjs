/* Starts the real server on a free port with a database of its own, and gives
   browser tests a page per person. */
import { spawn } from "node:child_process";
import { appendFileSync, cpSync, mkdtempSync, rmSync } from "node:fs";
import { createRequire } from "node:module";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";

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

export const startServer = async ({ port = 0, directory = mkdtempSync(join(tmpdir(), "desk-")), changedBundle = false } = {}) => {
  const assets = join(directory, "dist");
  if (changedBundle) {
    cpSync(join(root, "app/ui/dist"), assets, { recursive: true });
    appendFileSync(join(assets, "client.js"), '\nwindow.version = "next";');
  }
  const child = spawn(process.execPath, ["--no-warnings", "app/server/src/Main.res.mjs"], {
    cwd: root,
    env: { ...process.env, PORT: String(port), HOST: "127.0.0.1", DATABASE: join(directory, "desk.sqlite"), ...(changedBundle && { ASSETS: assets }) },
  });
  let output = "";
  child.stderr.on("data", (chunk) => (output += chunk));
  const url = await new Promise((resolve, reject) => {
    child.stdout.on("data", (chunk) => {
      output += chunk;
      const found = output.match(/http:\/\/[\d.]+:\d+/);
      if (found) resolve(found[0]);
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
    port: Number(new URL(url).port),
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

/* A browser context of its own per person. Errors in its console are kept. */
export const signIn = async (browser, url, name, path = "/tickets") => {
  const context = await browser.newContext();
  const page = await context.newPage();
  const problems = [];
  const watch = (page) => {
    page.on("console", (message) => {
      if (message.type() === "error") problems.push(message.text());
      if (message.text().includes("[Xote")) xoteWarnings.push(`${page.url()}: ${message.text()}`);
    });
    page.on("pageerror", (error) => problems.push(String(error)));
  };
  context.on("page", watch);
  watch(page);
  const domain = ["ada", "grace"].includes(name) ? "desk.test" : "example.test";
  await page.goto(`${url}/sign-in?next=${encodeURIComponent(path)}`);
  await page.getByLabel("Email").fill(`${name}@${domain}`);
  await page.getByLabel("Password").fill("demo");
  await page.getByRole("button", { name: "Sign in" }).click();
  await page.waitForURL(url + path);
  await page.waitForLoadState("load");
  return { page, context, problems };
};
