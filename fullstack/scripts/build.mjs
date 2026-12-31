/* `npm run build`: compiles every package and bundles every client. */
import { spawnSync } from "node:child_process";
import { join, resolve } from "node:path";
import { clientsOf, setupProblems } from "./packages.mjs";

const cwd = resolve(import.meta.dirname, "..");
const problems = setupProblems(cwd);
if (problems.length > 0) {
  problems.forEach((problem) => console.error(problem));
  process.exit(1);
}
const run = (command, ...args) => {
  const { status } = spawnSync(join(cwd, "node_modules/.bin", command), args, { cwd, stdio: "inherit" });
  if (status !== 0) process.exit(1);
};
run("rescript");
for (const { path } of clientsOf(cwd)) run("vite", "build", "--config", `${path}/vite.config.mjs`);
