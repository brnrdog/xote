#!/usr/bin/env node
/**
 * Installs the packed package into an empty project with install scripts
 * disabled, as npm 12 and pnpm do, and builds an `@xote.component` with it.
 *
 * Needs a ppx binary for this platform: `npm run ppx:build` first, or in CI
 * the prebuilt one. Run with `npm run test:ppx-install`.
 */

import { execSync } from "node:child_process";
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";

const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const version = (name) =>
  JSON.parse(readFileSync(join(repoRoot, "node_modules", name, "package.json"), "utf8")).version;
/* execSync goes through a shell, which npm and npx need on Windows. */
const run = (command, cwd) => execSync(command, { cwd, encoding: "utf8", stdio: ["ignore", "pipe", "inherit"] });

const project = mkdtempSync(join(tmpdir(), "xote-ppx-install-"));
try {
  const [{ filename, files }] = JSON.parse(
    run(`npm pack --json --ignore-scripts --pack-destination "${project}"`, repoRoot),
  );

  /* The tarball leaves out a binary built locally. Put it back below, so the
     test also runs in a checkout that has no prebuilt one. */
  const local = join(repoRoot, "ppx", "bin", "ppx-local.exe");
  if (files.some((file) => file.path === "ppx/bin/ppx-local.exe")) {
    throw new Error("ppx/bin/ppx-local.exe must not be packed");
  }

  writeFileSync(join(project, "package.json"), JSON.stringify({ name: "app", private: true }));
  writeFileSync(
    join(project, "rescript.json"),
    JSON.stringify({
      name: "app",
      sources: "src",
      "package-specs": { module: "esmodule", "in-source": true },
      suffix: ".res.mjs",
      dependencies: ["xote"],
      jsx: { version: 4, module: "XoteJSX" },
      "ppx-flags": ["xote/ppx/ppx"],
      "compiler-flags": ["-open Xote"],
    }),
  );
  mkdirSync(join(project, "src"));
  writeFileSync(
    join(project, "src", "Counter.res"),
    `let count = Signal.make(0)\n\n@xote.component\nlet make = () => <p> {"Count: "} {Signal.get(count)} </p>\n`,
  );

  const rescript = version("rescript");
  run(
    `npm install --ignore-scripts --no-audit --no-fund ./${filename} rescript@${rescript} @rescript/runtime@${rescript}`,
    project,
  );
  if (existsSync(local)) {
    const bin = join(project, "node_modules", "xote", "ppx", "bin");
    mkdirSync(bin, { recursive: true });
    cpSync(local, join(bin, "ppx-local.exe"));
  }
  run("npx rescript build", project);

  const output = readFileSync(join(project, "src", "Counter.res.mjs"), "utf8");
  /* The bare signal read in the JSX has become a reactive leaf. */
  if (!/\.child\(\(\) => /.test(output)) {
    throw new Error(`the ppx did not transform the component:\n${output}`);
  }
  console.log("✓ @xote.component builds from the packed package with install scripts disabled");
} finally {
  rmSync(project, { recursive: true, force: true });
}
