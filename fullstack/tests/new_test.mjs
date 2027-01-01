/* `npm run new`, in a copy of the sources. */
import assert from "node:assert/strict";
import { cpSync, existsSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, symlinkSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { after, test } from "node:test";
import { boundaryProblems } from "../scripts/check-boundaries.mjs";
import { makeApp } from "../scripts/new.mjs";
import { setupProblems } from "../scripts/packages.mjs";

const root = resolve(import.meta.dirname, "..");
const copies = [];
after(() => copies.forEach((path) => rmSync(path, { recursive: true })));
const copy = () => {
  const path = mkdtempSync(join(tmpdir(), "new-"));
  copies.push(path);
  for (const part of ["live", "examples", "package.json", "rescript.json"])
    cpSync(join(root, part), join(path, part), {
      recursive: true,
      filter: (source) => !/\/(node_modules|lib|dist)$|\.res\.mjs$/.test(source),
    });
  symlinkSync(join(root, "node_modules"), join(path, "node_modules"));
  return path;
};

for (const [from, old] of [
  ["minimal", /guestbook|minimal/i],
  ["lunch", /lunch/i],
])
  test(`an app made from ${from} keeps every rule, and nothing of the old name`, () => {
    const path = copy();
    assert.equal(makeApp(path, "todo-list", from), undefined);
    assert.deepEqual(boundaryProblems(path), []);
    assert.deepEqual(setupProblems(path), [
      '"todo-list-server" is not linked yet. Run `npm install`.',
      '"todo-list" is not linked yet. Run `npm install`.',
    ]);
    const made = join(path, "examples/todo-list");
    const files = readdirSync(made, { recursive: true }).filter((file) => statSync(join(made, file)).isFile());
    assert.equal(files.length > 8, true);
    for (const file of files) {
      assert.doesNotMatch(file, old);
      assert.doesNotMatch(readFileSync(join(made, file), "utf8"), old, file);
    }
    assert.match(makeApp(path, "todo-list", from), /is there already/);
  });

test("a name that would not work is refused, and nothing is written", () => {
  const path = copy();
  const config = readFileSync(join(path, "rescript.json"), "utf8");
  for (const [name, from, problem] of [
    [undefined, undefined, /Say a name/],
    ["Todo", undefined, /Say a name/],
    ["../todo", undefined, /Say a name/],
    ["array", undefined, /module Array already/],
    ["signal", undefined, /module Signal already/],
    ["app", undefined, /module App already/],
    ["ticketing", undefined, /package "ticketing" already/],
    ["vite", undefined, /package "vite" already/],
    ["todo", "desk", /no "desk" to start from/],
  ]) {
    assert.match(makeApp(path, name, from), problem);
    assert.equal(name === undefined || !existsSync(join(path, "examples", name)), true);
  }
  assert.equal(readFileSync(join(path, "rescript.json"), "utf8"), config);
});
