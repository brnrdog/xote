/* `npm test`: everything, cheapest first. Stops at the first step that fails. */
import { spawnSync } from "node:child_process";
import { resolve } from "node:path";
import { loadPlaywright } from "../tests/harness.mjs";

const cwd = resolve(import.meta.dirname, "..");
const step = (title, command, ...args) => {
  console.log(`\n── ${title}`);
  const { status } = spawnSync(command, args, { cwd, stdio: "inherit" });
  if (status !== 0) {
    console.error(`\nFAILED: ${title}`);
    process.exit(1);
  }
};
const tests = (title, ...files) =>
  step(title, process.execPath, "--no-warnings", "--test", "--test-reporter=dot", ...files);

step("Compile and bundle", "npm", "run", "--silent", "build");
step("Boundaries and bundle", process.execPath, "scripts/check-boundaries.mjs");
tests("Domain, codecs and pages: no server, DOM or database", "contexts/*/shared/tests/*_test.res.mjs", "kit/shared/tests/*_test.res.mjs");
tests("Stores and services", "contexts/*/server/tests/*_test.res.mjs");
tests("Server, concurrent requests, and the checks themselves", "kit/server/tests/*_test.res.mjs", "tests/server_test.mjs", "tests/boundaries_test.mjs", "examples/minimal/test.mjs");

if (loadPlaywright()) {
  tests("Browser", "tests/browser_test.mjs");
  console.log("\nAll passed.");
} else {
  console.log("\n!! SKIPPED: the browser tests. `playwright` cannot be loaded; install it and its Chromium, then run again.");
  console.log("Everything else passed.");
}
