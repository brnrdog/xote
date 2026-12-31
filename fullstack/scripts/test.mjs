/* `npm test`: everything, cheapest first. Stops at the first step that fails.
   `npm run test:domain` stops after the first tests. */
import { spawnSync } from "node:child_process";
import { existsSync } from "node:fs";
import { join, relative, resolve } from "node:path";
import { loadPlaywright } from "../tests/harness.mjs";
import { examplesOf, packagesOf } from "./packages.mjs";

const cwd = resolve(import.meta.dirname, "..");
const step = (title, command, ...args) => {
  console.log(`\n── ${title}`);
  const { status } = spawnSync(command, args, { cwd, stdio: "inherit" });
  if (status !== 0) {
    console.error(`\nFAILED: ${title}`);
    process.exit(1);
  }
};
const tests = (title, files) => {
  step(title, process.execPath, "--no-warnings", "--test", "--test-reporter=dot", ...files);
  console.log(files.map((file) => `   ${file}`).join("\n"));
};
const packages = packagesOf(cwd);
const testsOf = (packages) => packages.flatMap(({ tests }) => tests.map((file) => `${relative(cwd, file)}.mjs`));
const domain = () =>
  tests("Rules, codecs and pages: no server, DOM or database", testsOf(packages.filter(({ isShared }) => isShared)));

if (process.argv.includes("--domain")) {
  step("Compile", "node_modules/.bin/rescript");
  domain();
  process.exit();
}

const examples = examplesOf(cwd).map((name) => `examples/${name}/test.mjs`);
const [tested, untested] = [true, false].map((is) => examples.filter((file) => existsSync(join(cwd, file)) === is));

step("Compile and bundle", process.execPath, "scripts/build.mjs");
step("Boundaries and bundles", process.execPath, "scripts/check-boundaries.mjs");
domain();
tests("Stores and servers", testsOf(packages.filter(({ isShared }) => !isShared)));
tests("The whole server, and the checks themselves", ["tests/server_test.mjs", "tests/boundaries_test.mjs", "tests/bundle_test.mjs"]);
tests("Examples", tested);
if (loadPlaywright()) tests("Browser", ["tests/browser_test.mjs"]);

const without = packages.filter(({ tests, example }) => tests.length === 0 && !example).map(({ path }) => path);
console.log(`\nNo tests of their own: ${[...without, ...untested.map((file) => `${file} is missing`)].join(", ")}.`);
if (loadPlaywright()) console.log("All passed.");
else {
  console.log("!! SKIPPED: whatever needs a browser. `playwright` cannot be loaded; install it and its Chromium, then run again.");
  console.log("Everything else passed.");
}
