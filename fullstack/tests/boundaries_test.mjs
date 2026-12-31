/* Plants a violation of every rule in a copy of the sources, to show that the
   check can fail. */
import assert from "node:assert/strict";
import { cpSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { after, test } from "node:test";
import { build } from "vite";
import config from "../app/ui/vite.config.mjs";
import { boundaryProblems, bundleProblems, clientsOf, readBundle } from "../scripts/check-boundaries.mjs";

const root = resolve(import.meta.dirname, "..");
const temporary = [];
const directory = () => {
  const path = mkdtempSync(join(tmpdir(), "boundaries-"));
  temporary.push(path);
  return path;
};
after(() => temporary.forEach((path) => rmSync(path, { recursive: true })));

const copy = () => {
  const path = directory();
  for (const part of ["kit", "contexts", "app", "examples"])
    cpSync(join(root, part), join(path, part), {
      recursive: true,
      filter: (source) => !/\/(node_modules|lib|dist)$|\.mjs$/.test(source),
    });
  return path;
};

test("the sources keep every rule", () => assert.deepEqual(boundaryProblems(root), []));

const plant = (name, file, change, expected) =>
  test(`caught: ${name}`, () => {
    const path = copy();
    const text = readFileSync(join(path, file), "utf8");
    writeFileSync(join(path, file), change(text));
    const problems = boundaryProblems(path);
    assert.equal(problems.length, 1, problems.join("\n"));
    assert.match(problems[0], expected);
  });
const append = (code) => (text) => `${text}\n${code}\n`;
const depend = (name, kind = "dependencies") => (text) => {
  const config = JSON.parse(text);
  config[kind].push(name);
  return JSON.stringify(config);
};

const ticketing = "contexts/ticketing/shared";
plant("shared code on a server package", `${ticketing}/rescript.json`, depend("ticketing-server"), /cannot depend on server/);
plant("the same for its tests", `${ticketing}/rescript.json`, depend("ticketing-server", "dev-dependencies"), /cannot depend on server/);
plant("a context on another", `${ticketing}/rescript.json`, depend("accounts"), /contexts do not know each other/);
plant("a context's server on another's", "contexts/ticketing/server/rescript.json", depend("accounts-server"), /contexts do not/);
plant("the kit on a context", "kit/shared/rescript.json", depend("ticketing"), /the kit does not know/);
plant("the kit speaking of a context", "kit/server/src/Live.res", append("/* As in Ticketing. */"), /speaks of "Ticketing"/);
plant("a module that is not public", "app/ui/src/App.res", append("let x = Ticketing.TicketText.error"), /App\.res:\d+ .*TicketText.*not in "public"/);
plant("the same through `open`", "app/server/src/Main.res", append("let x = Live.make"), /KitServer\.Live.*not in "public"/);
plant("renaming a context", "app/server/src/Wiring.res", append("module T = Ticketing"), /renames all of Ticketing/);
plant("a clock in the domain", `${ticketing}/src/Ticket.res`, append("let now = () => Date.now()"), /uses Date/);
plant("a signal in the domain", `${ticketing}/src/Ticket.res`, append("let f = x => Signal.get(x)"), /uses Signal/);
plant("Node in shared code", `${ticketing}/src/Api.res`, append('@module("node:fs") external read: string => string = "read"'), /uses Node/);
plant("the bundler's variables", `${ticketing}/src/Api.res`, append("let key = %raw(`import.meta.env.VITE_KEY`)"), /import\.meta/);
plant("the same as a binding", `${ticketing}/src/Api.res`, append('@val @scope(("import", "meta")) external env: dict<string> = "env"'), /import\.meta/);
plant("the example's screens on its server", "examples/minimal/shared/rescript.json", depend("guestbook-server"), /cannot depend on server/);
plant("the example on the app", "examples/minimal/server/rescript.json", depend("ticketing"), /an example uses the kit and its own packages/);
plant("a package of nobody", `${ticketing}/rescript.json`, depend("secrets"), /knows no such package/);
plant("a condition on page.data", `${ticketing}/src/TicketList.res`, append("let f = page =>\n  switch Signal.get(page.data).tickets {\n  | _ => 1\n  }"), /condition on page\.data/);
plant("the same with an arrow", `${ticketing}/src/TicketList.res`, append("let f = page =>\n  switch page.data->Signal.get {\n  | _ => 1\n  }"), /condition on page\.data/);
plant("the same with a question mark", `${ticketing}/src/TicketList.res`, append("let f = page => Signal.get(page.data).tickets == [] ? <p /> : <ul />"), /condition on page\.data/);
plant("an effect in a component body", `${ticketing}/src/TicketList.res`, append("let f = () => { Effect.run(() => None) }"), /outside View\.onMount/);
plant("a signal every request shares", `${ticketing}/src/TicketList.res`, append("let count = Signal.make(0)"), /Signal\.make.*module level/);
plant("the same inside a module", `${ticketing}/src/TicketList.res`, append("module M = {\n  let seen: ref<int> = ref(0)\n}"), /ref.*module level/);
for (const [name, value] of [
  ["an empty dict", "dict{}"],
  ["an empty array", "[]"],
  ["a signal in an object", '{"n": Signal.make(0)}'],
  ["a signal in a tuple", "(1, Signal.make(0))"],
  ["a piped signal", "0->Signal.make"],
  ["a map from an array", "Map.fromArray([])"],
  ["a dict from an array", "Dict.fromArray([])"],
  ["a ref written as a record", "{contents: None}"],
  ["a mutable map of Belt", "Belt.MutableMap.String.make()"],
  ["a map made in JavaScript", "%raw(`new Map()`)"],
])
  plant(`shared by every request: ${name}`, `${ticketing}/src/TicketList.res`, append(`let shared = ${value}`), /at module level/);
plant("another context's table", "contexts/ticketing/server/src/TicketStore.res", append('let q = "SELECT * FROM accounts"'), /table "accounts"/);

test("an effect inside View.onMount is allowed", () => {
  const path = copy();
  const file = join(path, ticketing, "src/TicketList.res");
  writeFileSync(file, readFileSync(file, "utf8") + "\nlet f = () => View.onMount(() => Effect.run(() => None))\n");
  assert.deepEqual(boundaryProblems(path), []);
});

test("what a function makes, and a second domain module, are allowed", () => {
  const path = copy();
  const file = join(path, ticketing, "src/TicketList.res");
  writeFileSync(file, readFileSync(file, "utf8") + "\nlet make = {run: (a, b) => {\n  let seen = Map.make()\n  seen\n}, list: [1]}\n");
  assert.deepEqual(boundaryProblems(path), []);
  const domain = join(path, ticketing, "src/User.res");
  writeFileSync(domain, "let x = 1\n");
  const ticket = join(path, "contexts/accounts/shared/src/User.res");
  writeFileSync(ticket, readFileSync(ticket, "utf8") + "\nlet self = x => User.isAgent(x)\n");
  assert.deepEqual(boundaryProblems(path), []);
});

for (const { path } of clientsOf(root))
  test(`no server module, and none of the server's words, in the bundle of ${path}`, () =>
    assert.deepEqual(bundleProblems(root, readBundle(join(root, path, "dist"))), []));

for (const text of ["SELECT * FROM accounts WHERE email = ?", "INSERT INTO tickets", "ada@desk.test", "demo"])
  test(`caught in the bundle's text: ${text}`, () =>
    assert.equal(bundleProblems(root, { modules: [], code: `f("${text}")` }).length, 1));

test("caught: a client that imports a server module", async () => {
  const path = directory();
  const entry = join(path, "entry.mjs");
  const password = join(root, "contexts/accounts/server/src/Password.res.mjs");
  symlinkSync(join(root, "node_modules"), join(path, "node_modules"));
  writeFileSync(entry, `import * as Password from ${JSON.stringify(password)}; globalThis.leak = () => Password.hash("x");`);
  await build({
    ...config,
    configFile: false,
    logLevel: "silent",
    build: {
      ...config.build,
      outDir: join(path, "dist"),
      rollupOptions: { ...config.build.rollupOptions, input: entry, external: /^node:/ },
    },
  });
  const problems = bundleProblems(root, readBundle(join(path, "dist"))).join("\n");
  assert.match(problems, /contains contexts\/accounts\/server\/src\/Password\.res\.mjs/);
  assert.match(problems, /contains \/scrypt\//);
  assert.match(problems, /contains .*node:/);
});
