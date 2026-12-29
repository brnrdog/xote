#!/usr/bin/env node
/**
 * Compiles `tests/consumer` against a staged copy of the publishable package,
 * so the public API boundary is checked the way a downstream app sees it.
 *
 *   allowed/    must compile              - the documented API stays usable
 *   deprecated/ must compile, with a warning - API on its way out still works
 *   forbidden/  must NOT compile          - implementation details are unreachable
 *
 * Run with `npm run test:boundary`.
 */

import { execFileSync, spawnSync } from "node:child_process";
import { cpSync, existsSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath, pathToFileURL } from "node:url";

const repoRoot = resolve(dirname(fileURLToPath(import.meta.url)), "..");
const fixtureRoot = join(repoRoot, "tests", "consumer");
const forbiddenDir = join(fixtureRoot, "forbidden");
const deprecatedDir = join(fixtureRoot, "deprecated");
const probeDir = join(fixtureRoot, "probe");
const v13 = process.argv.includes("--v13");
const toolchainRoot = v13 ? mkdtempSync(join(tmpdir(), "xote-v13-")) : repoRoot;
const rescriptBin = join(toolchainRoot, "node_modules", ".bin", "rescript");

function installV13() {
  const signals = JSON.parse(readFileSync(join(repoRoot, "node_modules/rescript-signals/package.json"), "utf8")).version;
  execFileSync("npm", [
    "install", "--prefix", toolchainRoot, "--no-audit", "--no-fund", "--ignore-scripts",
    "rescript@13.0.0-alpha.8", "@rescript/runtime@13.0.0-alpha.8", "rescript-signals@" + signals,
  ], { stdio: "inherit" });
}

/* `files` from the root package.json, minus `dist` - the fixture builds from
   source rather than from the bundled output. */
const PUBLISHED = ["src", "rescript.json", "package.json"];

/* Dependencies the staged package and the fixture both resolve against. */
const LINKED_DEPS = ["rescript", "rescript-signals", "@rescript/runtime"];

const green = (s) => `[32m${s}[0m`;
const red = (s) => `[31m${s}[0m`;
const dim = (s) => `[2m${s}[0m`;

function stagePackage() {
  const staging = mkdtempSync(join(tmpdir(), "xote-boundary-"));
  const pkgDir = join(staging, "node_modules", "xote");
  mkdirSync(pkgDir, { recursive: true });

  for (const entry of PUBLISHED) {
    cpSync(join(repoRoot, entry), join(pkgDir, entry), {
      recursive: true,
      /* Compiled output and lockfiles are not part of the published surface. */
      filter: (src) => !src.includes(`${"/"}lib${"/"}`) && !src.endsWith("/lib"),
    });
  }

  for (const dep of LINKED_DEPS) {
    const target = join(toolchainRoot, "node_modules", dep);
    if (!existsSync(target)) {
      throw new Error(`missing dependency ${dep} - run npm install first`);
    }
    const linkPath = join(staging, "node_modules", dep);
    mkdirSync(dirname(linkPath), { recursive: true });
    symlinkSync(target, linkPath);
  }

  return staging;
}

/**
 * Builds the fixture inside `staging`. The fixture is copied in rather than
 * built in place so the repo's own `lib/` is never touched.
 */
function build(staging) {
  const workDir = join(staging, "fixture");
  rmSync(workDir, { recursive: true, force: true });
  cpSync(fixtureRoot, workDir, { recursive: true });
  mkdirSync(join(workDir, "probe"), { recursive: true });
  if (v13) {
    cpSync(join(fixtureRoot, "v13", "NativeInterop.res"), join(workDir, "allowed", "NativeInterop.res"));
  }
  symlinkSync(join(staging, "node_modules"), join(workDir, "node_modules"));

  // ReScript 13 reports successful-build diagnostics on stderr, too.
  const result = spawnSync(rescriptBin, ["build"], {
    cwd: workDir,
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
  });
  return { ok: result.status === 0, output: `${result.stdout ?? ""}${result.stderr ?? ""}${result.error ?? ""}` };
}

function expectedSymbol(source, marker) {
  const match = source.match(new RegExp(`${marker}:\\s*(\\S+)`));
  if (!match) {
    throw new Error(`fixture is missing an \`${marker}:\` marker`);
  }
  return match[1];
}

/* Returns the number of failed probes. */
async function runProbes(staging) {
  let failures = 0;

  rmSync(probeDir, { recursive: true, force: true });
  mkdirSync(probeDir, { recursive: true });

  process.stdout.write("\n[1mConsumer boundary[0m\n");
  process.stdout.write(dim("------------------\n"));

  /* The baseline gates everything else. If the fixture cannot build at all -
     a missing dependency, a broken staged package - every probe below fails for
     that one reason, and 18 red lines about the API boundary would be a lie. */
  const baseline = build(staging);
  if (!baseline.ok) {
    process.stdout.write(`   ${red("✗")} documented API compiles from a consumer package\n`);
    process.stdout.write(`${baseline.output}\n`);
    process.stdout.write(
      `  ${red("the fixture does not build, so no probe below would mean anything")}\n\n`,
    );
    return 1;
  }
  process.stdout.write(`   ${green("✓")} documented API compiles from a consumer package\n`);

  if (v13) {
    const { JSDOM } = await import("jsdom");
    const dom = new JSDOM('<div id="root"></div>', { url: "https://xote.test/" });
    for (const name of ["window", "document", "HTMLElement", "Node", "Event", "MouseEvent", "KeyboardEvent", "InputEvent"]) {
      globalThis[name] = name === "window" ? dom.window : dom.window[name];
    }
    const test = await import(pathToFileURL(join(staging, "fixture", "allowed", "NativeInterop.res.mjs")).href);
    try {
      test.run();
      process.stdout.write(`   ${green("✓")} independent native DOM classes, events, reactive mount and hydration\n`);
    } finally {
      dom.window.close();
    }
  }

  const deprecatedCases = readdirSync(deprecatedDir).filter((f) => f.endsWith(".res")).sort();
  for (const file of deprecatedCases) {
    const source = readFileSync(join(deprecatedDir, file), "utf8");
    const symbol = expectedSymbol(source, "expect-deprecated");

    writeFileSync(join(probeDir, "Probe.res"), source);
    const result = build(staging);
    rmSync(join(probeDir, "Probe.res"), { force: true });

    const name = file.replace(/\.res$/, "");
    if (!result.ok) {
      failures += 1;
      process.stdout.write(`   ${red("✗")} ${name} still compiles\n`);
      process.stdout.write(`     ${red("removing it is a breaking change - it must stay until the next major")}\n`);
      process.stdout.write(`${result.output}\n`);
    } else if (!result.output.includes("deprecated")) {
      failures += 1;
      process.stdout.write(`   ${red("✗")} ${name} still compiles\n`);
      process.stdout.write(`     ${red(`compiled, but ${symbol} never warned it is deprecated`)}\n`);
    } else {
      process.stdout.write(`   ${green("✓")} ${name} still compiles, with a deprecation warning\n`);
    }
  }

  const cases = readdirSync(forbiddenDir).filter((f) => f.endsWith(".res")).sort();
  for (const file of cases) {
    const source = readFileSync(join(forbiddenDir, file), "utf8");
    const symbol = expectedSymbol(source, "expect-error");

    writeFileSync(join(probeDir, "Probe.res"), source);
    const result = build(staging);
    rmSync(join(probeDir, "Probe.res"), { force: true });

    const name = file.replace(/\.res$/, "");
    if (result.ok) {
      failures += 1;
      process.stdout.write(`   ${red("✗")} ${name} is unreachable\n`);
      process.stdout.write(`     ${red(`compiled, but ${symbol} should not be reachable`)}\n`);
    } else if (!result.output.includes(symbol)) {
      failures += 1;
      process.stdout.write(`   ${red("✗")} ${name} is unreachable\n`);
      process.stdout.write(`     ${red(`failed, but the error never mentions ${symbol}`)}\n`);
      process.stdout.write(`${result.output}\n`);
    } else {
      process.stdout.write(`   ${green("✓")} ${name} is unreachable\n`);
    }
  }

  const total = cases.length + deprecatedCases.length + 1;
  const passed = total - failures;
  process.stdout.write(
    `  ${green(`${passed} passed`)}, ${failures > 0 ? red(`${failures} failed`) : "0 failed"}\n\n`,
  );

  return failures;
}

function runV13Ppx(staging) {
  const example = join(staging, "ppx-example");
  const source = join(repoRoot, "ppx", "example");
  const ppx = join(repoRoot, "ppx");
  if (!existsSync(join(ppx, "ppx"))) throw new Error("Run npm run ppx:build first");
  mkdirSync(example, { recursive: true });
  for (const entry of ["rescript.json", "package.json", "verify.mjs", "golden.mjs", "sitemap.mjs", "src"]) {
    cpSync(join(source, entry), join(example, entry), {
      recursive: true,
      filter: file => !file.endsWith(".res.mjs"),
    });
  }
  symlinkSync(join(staging, "node_modules"), join(example, "node_modules"));
  symlinkSync(ppx, join(staging, "node_modules", "xote-tracked-ppx"));
  symlinkSync(join(repoRoot, "node_modules", "jsdom"), join(staging, "node_modules", "jsdom"));
  execFileSync(rescriptBin, ["build"], { cwd: example, stdio: "inherit" });
  for (const script of ["verify.mjs", "golden.mjs", "sitemap.mjs"]) {
    execFileSync(process.execPath, [script], { cwd: example, stdio: "inherit" });
  }
}

let staging;
let failures = 0;
try {
  if (v13) installV13();
  console.log("ReScript", JSON.parse(readFileSync(join(toolchainRoot, "node_modules/rescript/package.json"), "utf8")).version);
  staging = stagePackage();
  failures = await runProbes(staging);
  if (v13 && process.argv.includes("--ppx") && failures === 0) runV13Ppx(staging);
} finally {
  rmSync(probeDir, { recursive: true, force: true });
  if (staging) rmSync(staging, { recursive: true, force: true });
  if (v13) rmSync(toolchainRoot, { recursive: true, force: true });
}

process.exit(failures > 0 ? 1 : 0);
