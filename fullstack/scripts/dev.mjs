/* `npm run dev` for the support desk, `npm run dev <name>` for `examples/<name>`:
   compiles, bundles and restarts the server after every change. An open page
   reloads when its script or style has changed. After a deploy it would only say
   that a new version is out: the reload is in the bundle this makes, see
   `kit/server/vite.mjs`. */
import { spawn } from "node:child_process";
import { mkdirSync, watch } from "node:fs";
import { join, resolve } from "node:path";
import { clientsOf, examplesOf, packagesOf, setupProblems } from "./packages.mjs";

const cwd = resolve(import.meta.dirname, "..");
const name = process.argv[2];
const examples = examplesOf(cwd);
const problems = setupProblems(cwd);
if (name && !examples.includes(name))
  problems.push(`There is no example "${name}". Say one of: ${examples.join(", ")}; or nothing, for the support desk.`);
if (problems.length > 0) {
  problems.forEach((problem) => console.error(problem));
  process.exit(1);
}

const main = name ? `examples/${name}/server/src/Main.res.mjs` : "app/server/src/Main.res.mjs";
const client = clientsOf(cwd).find(({ example }) => example === name).path;
const bin = (command) => join(cwd, "node_modules/.bin", command);

const children = new Set();
const run = (command, ...args) => {
  const child = spawn(command, args, { cwd, stdio: "inherit", env: { ...process.env, RELOAD_PAGES: "1" } });
  children.add(child);
  child.on("exit", () => children.delete(child));
  return child;
};
const stop = (status) => {
  children.forEach((child) => child.kill());
  process.exit(status);
};
process.on("SIGINT", () => stop(0));
process.on("SIGTERM", () => stop(0));

/* The bundler needs what the compiler writes, so the first compile comes first. */
const compiled = await new Promise((resolve) => run(bin("rescript")).on("exit", resolve));
if (compiled !== 0) process.exit(1);

let server;
const restart = async () => {
  if (server && children.has(server)) {
    const old = server;
    await new Promise((resolve) => {
      old.on("exit", resolve);
      old.kill();
    });
  }
  server = run(process.execPath, "--no-warnings", main);
};
/* One change writes several files. The first bundle starts the server. */
let timer;
let restarting = Promise.resolve();
const changed = () => {
  clearTimeout(timer);
  timer = setTimeout(() => (restarting = restarting.then(restart)), 300);
};

const dist = join(cwd, client, "dist");
mkdirSync(dist, { recursive: true });
watch(dist, changed);
for (const { path, example } of packagesOf(cwd))
  if (!example || example === name)
    watch(join(cwd, path, "src"), { recursive: true }, (_, file) => file?.endsWith(".mjs") && changed());

/* Without one of them, changes would be ignored without a word. */
const watcher = (command, ...args) =>
  run(bin(command), ...args).on("exit", () => {
    console.error(`\n\`${command}\` has stopped, for the reason above, so \`npm run dev\` stops too. Start it again.`);
    stop(1);
  });
watcher("rescript", "watch");
watcher("vite", "build", "--watch", "--config", `${client}/vite.config.mjs`);
