/* Plants a violation of every rule in a copy of the sources, to show that the
   check can fail. */
import assert from "node:assert/strict";
import { cpSync, mkdtempSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { after, test } from "node:test";
import { build } from "vite";
import config from "../examples/desk/shared/vite.config.mjs";
import { boundaryProblems, bundleProblems, readBundle } from "../scripts/check-boundaries.mjs";
import { clientsOf, setupProblems } from "../scripts/packages.mjs";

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
  for (const part of ["live", "examples", "package.json", "rescript.json"])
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

const desk = "examples/desk";
const ticketing = `${desk}/contexts/ticketing/shared`;
plant("shared code on a server package", `${ticketing}/rescript.json`, depend("ticketing-server"), /cannot depend on server/);
plant("the same for its tests", `${ticketing}/rescript.json`, depend("ticketing-server", "dev-dependencies"), /cannot depend on server/);
plant("a context on another", `${ticketing}/rescript.json`, depend("accounts"), /contexts do not know each other/);
plant("a context's server on another's", `${desk}/contexts/ticketing/server/rescript.json`, depend("accounts-server"), /contexts do not/);
plant("a context on the app around it", `${ticketing}/rescript.json`, depend("support-desk"), /does not know the app/);
plant("Xote Live on a context", "live/shared/rescript.json", depend("ticketing"), /Xote Live does not know/);
plant("Xote Live speaking of a context", "live/server/src/Streams.res", append("/* As in Ticketing. */"), /speaks of "Ticketing"/);
plant("a module that is not public", `${desk}/shared/src/App.res`, append("let x = Ticketing.TicketText.error"), /App\.res:\d+ .*TicketText.*not in "public"/);
plant("the same through `open`", `${desk}/server/src/Main.res`, append("let x = Streams.make"), /LiveServer\.Streams.*not in "public"/);
plant("renaming a context", `${desk}/server/src/Wiring.res`, append("module T = Ticketing"), /renames all of Ticketing/);
plant("a clock in the domain", `${ticketing}/src/Ticket.res`, append("let now = () => Date.now()"), /uses Date/);
plant("a signal in the domain", `${ticketing}/src/Ticket.res`, append("let f = x => Signal.get(x)"), /uses Signal/);
plant("rules that nobody checks", `${ticketing}/package.json`, (text) => text.replace('"domain"', '"rules"'), /does not say which modules hold its rules/);
plant("the same for an example", "examples/minimal/shared/package.json", (text) => text.replace('"domain"', '"rules"'), /does not say which modules/);
plant("a domain module that is not there", `${ticketing}/package.json`, (text) => text.replace('"Ticket"', '"Ticket", "Rota"'), /names "Rota"/);
plant("Node in shared code", `${ticketing}/src/Api.res`, append('@module("node:fs") external read: string => string = "read"'), /uses Node/);
plant("the bundler's variables", `${ticketing}/src/Api.res`, append("let key = %raw(`import.meta.env.VITE_KEY`)"), /import\.meta/);
plant("the same as a binding", `${ticketing}/src/Api.res`, append('@val @scope(("import", "meta")) external env: dict<string> = "env"'), /import\.meta/);
plant("the example's screens on its server", "examples/minimal/shared/rescript.json", depend("guestbook-server"), /cannot depend on server/);
plant("an example on another", "examples/minimal/server/rescript.json", depend("ticketing"), /an example uses Xote Live and its own packages/);
plant("an example that serves another's files", "examples/minimal/server/src/Main.res", (text) => text.replace("examples/minimal", "examples/lunch"), /names examples\/lunch, which is another app/);
plant("an example with another's database", "examples/lunch/server/src/Main.res", (text) => text.replace("data/lunch.", "data/desk."), /Name it data\/lunch\.sqlite/);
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
plant("another context's table", `${desk}/contexts/ticketing/server/src/TicketStore.res`, append('let q = "SELECT * FROM accounts"'), /table "accounts"/);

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
  writeFileSync(join(path, ticketing, "src/Rota.res"), "let x = 1\n");
  const manifest = join(path, ticketing, "package.json");
  writeFileSync(manifest, readFileSync(manifest, "utf8").replace('"Ticket"', '"Ticket", "Rota"'));
  const ticket = join(path, ticketing, "src/Ticket.res");
  writeFileSync(ticket, readFileSync(ticket, "utf8") + "\nlet self = Rota.x\n");
  assert.deepEqual(boundaryProblems(path), []);
});

test("a package that is not compiled, not linked or named twice is reported", () => {
  const path = copy();
  symlinkSync(join(root, "node_modules"), join(path, "node_modules"));
  assert.deepEqual(setupProblems(path), []);
  cpSync(join(path, "examples/minimal"), join(path, "examples/other"), { recursive: true });
  const rename = (file, from, to) => writeFileSync(join(path, file), readFileSync(join(path, file), "utf8").replace(from, to));
  assert.deepEqual(setupProblems(path).map((problem) => problem.split(" ").slice(0, 7).join(" ")), [
    "examples/other/server has a name or a namespace",
    "examples/other/shared has a name or a namespace",
  ]);
  rename("examples/other/server/rescript.json", '"guestbook-server"', '"other-server"');
  rename("examples/other/server/rescript.json", '"GuestbookServer"', '"OtherServer"');
  rename("examples/other/server/package.json", '"guestbook-server"', '"other-server"');
  rename("rescript.json", '"guestbook-server"', '"guestbook-server", "other-server"');
  rename("examples/other/shared/rescript.json", '"GuestbookApp"', '"Other"');
  rename("examples/other/shared/rescript.json", '"guestbook"', '"other"');
  assert.deepEqual(setupProblems(path), [
    'examples/other/shared is not compiled. Add "other" to the `dependencies` in rescript.json.',
    "examples/other/shared has one name in package.json and another in rescript.json.",
    '"other-server" is not linked yet. Run `npm install`.',
  ]);
  rename("examples/other/shared/package.json", '"guestbook"', '"other"');
  rename("rescript.json", '"guestbook"', '"guestbook", "other", "gone"');
  assert.deepEqual(setupProblems(path), [
    'rescript.json names "gone", and no package has that name.',
    '"other-server" is not linked yet. Run `npm install`.',
    '"other" is not linked yet. Run `npm install`.',
  ]);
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
  const password = join(root, "live/server/src/Password.res.mjs");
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
  assert.match(problems, /contains live\/server\/src\/Password\.res\.mjs/);
  assert.match(problems, /contains \/scrypt\//);
  assert.match(problems, /contains .*node:/);
});
