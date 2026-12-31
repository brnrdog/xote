/* `npm run example <name>`: starts the server of `examples/<name>`. */
import { resolve } from "node:path";
import { examplesOf } from "./packages.mjs";

const root = resolve(import.meta.dirname, "..");
const examples = examplesOf(root);
const name = process.argv[2];
if (!examples.includes(name)) {
  console.error(`Say which: ${examples.map((name) => `npm run example ${name}`).join(", ")}`);
  process.exit(1);
}
await import("./build.mjs");
await import(`../examples/${name}/server/src/Main.res.mjs`);
