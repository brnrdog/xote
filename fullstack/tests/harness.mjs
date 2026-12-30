/* Starts the real server on a free port with a database of its own, and gives
   browser tests a page per person. */
import { spawn } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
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

export const startServer = async ({ port = 0, directory = mkdtempSync(join(tmpdir(), "desk-")) } = {}) => {
  const child = spawn(process.execPath, ["--no-warnings", "app/server/src/Main.res.mjs"], {
    cwd: root,
    env: { ...process.env, PORT: String(port), HOST: "127.0.0.1", DATABASE: join(directory, "desk.sqlite") },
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
      child.on("exit", resolve);
      child.kill("SIGKILL");
    });
  return {
    url,
    port: Number(new URL(url).port),
    directory,
    errors: () => output,
    stop,
    remove: async () => {
      await stop();
      rmSync(directory, { recursive: true, force: true });
    },
  };
};

/* A browser context of its own per person. Problems in its console are kept. */
export const signIn = async (browser, url, name, path = "/tickets") => {
  const context = await browser.newContext();
  const page = await context.newPage();
  const problems = [];
  const watch = (page) => {
    page.on("console", (message) => message.type() === "error" && problems.push(message.text()));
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
