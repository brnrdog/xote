/* `npm test`: everything, cheapest first. Stops at the first step that fails.
   `npm run test:domain` stops after the first tests. */
import { spawnSync } from "node:child_process";
import { readdirSync } from "node:fs";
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

/* `test.mjs`, or several with names such as `server_test.mjs`. */
const testsOfExample = (name) =>
  readdirSync(join(cwd, "examples", name))
    .filter((file) => /^(\w+_)?test\.mjs$/.test(file))
    .map((file) => `examples/${name}/${file}`);
const examples = examplesOf(cwd);
const untested = examples.filter((name) => testsOfExample(name).length === 0);

step("Compile and bundle", process.execPath, "scripts/build.mjs");
step("Boundaries and bundles", process.execPath, "scripts/check-boundaries.mjs");
domain();
tests("Stores and servers", testsOf(packages.filter(({ isShared }) => !isShared)));
tests("The checks themselves", ["tests/boundaries_test.mjs", "tests/bundle_test.mjs"]);
tests("Listening, and new apps", ["tests/listening_test.mjs", "tests/new_test.mjs"]);
tests("The examples, whole and in the browser", examples.flatMap(testsOfExample));

const without = packages.filter(({ tests, example }) => tests.length === 0 && !example).map(({ path }) => path);
console.log(`\nNo tests of their own: ${[...without, ...untested.map((name) => `examples/${name} has no test.mjs`)].join(", ")}.`);
if (loadPlaywright()) console.log("All passed.");
else {
  console.log("!! SKIPPED: whatever needs a browser. `playwright` cannot be loaded; install it and its Chromium, then run again.");
  console.log("Everything else passed.");
}
