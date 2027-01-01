/* The boundaries the compiler does not keep. It already refuses a package that
   is not in `dependencies`; this script says which may be there, and more.

   It reads source text, so it catches mistakes, not somebody who hides one.
   It does not see types. So at module level it misses a record with a `mutable`
   field, and whatever a function returns.
   `tests/boundaries_test.mjs` plants a violation of every rule. */
import { existsSync, readFileSync } from "node:fs";
import { basename, join, relative, resolve } from "node:path";
import { clientsOf, packagesOf } from "./packages.mjs";

/* What a module with business rules may use, besides data and the other ones of
   its package. A package names them under `domain` in its `package.json`. */
const allowedInDomain = ["Array", "String", "Option", "Result", "Int", "Float", "Dict", "Math"];

/* Runs in the browser only, for as long as the page: its effects may stay. */
const mayRunEffects = ["live/shared/src/Client.res"];

/* Packages from elsewhere that a `rescript.json` may name. */
const outside = ["xote"];

/* In no bundle: only the server's sources have a reason to contain them. The last
   two are the seeded sign-ins. */
const serverOnlyText = [
  /CREATE TABLE/,
  /\bSELECT [^"'`;]+ FROM\b/,
  /INSERT INTO/,
  /scrypt/,
  /password_hash/,
  /["'`]node:/,
  /["'`]demo["'`]/,
  /@(desk|example)\.test/,
];

const mayDependOn = (from, to) => {
  /* For tests only. The compiler keeps `src` out of `dev-dependencies`. */
  if (to.path === "live/testing") return undefined;
  if (from.isShared && !to.isShared) return "code for the browser cannot depend on server or test code";
  if (from.context && to.context && from.context !== to.context)
    return "contexts do not know each other; connect them in the server or the App.res of the app";
  if (from.example !== to.example && !to.path.startsWith("live/") && !from.path.startsWith("live/"))
    return "an example uses Xote Live and its own packages, and nothing uses an example";
  if (from.path.startsWith("live/") && !to.path.startsWith("live/")) return "Xote Live does not know the app";
  if (from.context && to.example && !to.context) return "a context does not know the app around it";
  return undefined;
};

const withoutComments = (text) => text.replace(/\/\*[^]*?\*\/|\/\/.*/g, (found) => found.replace(/[^\n]/g, " "));
const withoutStrings = (text) => text.replace(/"(?:\\.|[^"\\])*"/g, '""');

/* Blanks the arguments of every `View.onMount(...)`. */
const withoutOnMount = (text) => {
  let start;
  while ((start = text.indexOf("View.onMount(")) >= 0) {
    const end = closing(text, start + "View.onMount".length);
    text = text.slice(0, start) + text.slice(start, end).replace(/[^\n]/g, " ") + text.slice(end);
  }
  return text;
};

/* The index after the bracket that closes the one at `start`. */
const closing = (text, start) => {
  let end = start;
  let depth = 0;
  do {
    if ("([{".includes(text[end])) depth++;
    if (")]}".includes(text[end])) depth--;
    end++;
  } while (depth > 0 && end < text.length);
  return end;
};

/* Every module-level value up to its first `=>`, since what follows runs later:
   `[text, index]`. Goes by indentation, inside `module X = {` too. */
const moduleValues = (text) => {
  const values = [];
  let level = "";
  let index = 0;
  for (const line of text.split("\n")) {
    if (line === level.slice(2) + "}") level = level.slice(2);
    if (new RegExp(`^${level}module \\w+.* = \\{$`).test(line)) level += "  ";
    if (line.startsWith(`${level}let `)) {
      const next = text.slice(index + 1).search(new RegExp(`\n {0,${level.length}}[^\\s)\\]}]`));
      values.push([text.slice(index, next < 0 ? undefined : index + 1 + next).split("=>")[0], index]);
    }
    index += line.length + 1;
  }
  return values;
};
const keepsState =
  /\b(?:Signal|MaybeSignal|Computed|Async|Resource|Map|Set|WeakMap|Dict|Array)\.make\b|\b(?:Map|Set|Dict)\.from\w+|\bBelt\.(?:Mutable|Hash)\w+|\bref\(|\{\s*contents:|(?<!~\w+=)\bdict\{\s*\}|(?<!~\w+)=\s*\[\s*\]|%raw\(`new\b/;

/* `if`, `switch` or `? :` on the whole of `page.data`, however it is read. */
const conditionOnData =
  /\b(?:if|switch) [^{]*(?:Signal\.get\(page\.data\)|page\.data->Signal\.get)|(?:Signal\.get\(page\.data\)|page\.data->Signal\.get)[^{}\n]* \? /g;

export const boundaryProblems = (root) => {
  const packages = packagesOf(root);
  const problems = [];
  const report = (where, text, index, message) =>
    problems.push(`${where}${text ? `:${text.slice(0, index).split("\n").length}` : ""}  ${message}`);

  for (const from of packages) {
    for (const name of from.dependencies) {
      const to = packages.find((other) => other.name === name);
      const problem = to ? mayDependOn(from, to) : outside.includes(name) ? undefined : "this check knows no such package";
      if (problem) report(`${from.path}/rescript.json`, "", 0, `depends on "${name}", but ${problem}.`);
    }

    if (from.isShared && (from.context || from.example) && !from.domain)
      report(`${from.path}/package.json`, "", 0, `does not say which modules hold its rules. Add "domain": ["Name"], or [] if there are none.`);
    for (const name of (from.domain ?? []).filter((name) => !from.modules.includes(name)))
      report(`${from.path}/package.json`, "", 0, `names "${name}" under "domain", and there is no such module.`);

    for (const file of from.sources) {
      const where = relative(root, file);
      const code = withoutComments(readFileSync(file, "utf8"));
      const text = withoutStrings(code);
      const each = (pattern, act) => [...text.matchAll(pattern)].forEach((found) => act(found, found.index));

      for (const to of packages.filter((other) => other !== from)) {
        const hidden = to.modules.filter((name) => !to.public.includes(name));
        const opened = new RegExp(`\\bopen ${to.namespace}\\b(?!\\.)`).test(text);
        for (const name of hidden) {
          const own = from.modules.includes(name);
          const pattern = opened && !own ? `\\b(${to.namespace}\\.)?${name}\\.` : `\\b${to.namespace}\\.${name}\\b`;
          each(new RegExp(pattern, "g"), (_, index) =>
            report(where, text, index, `uses ${to.namespace}.${name}, which is not in "public" of ${to.path}/rescript.json.`),
          );
        }
        if (to.context) {
          each(new RegExp(`\\b(open|include|module \\w+ =) ${to.namespace}\\b(?!\\.)`, "g"), (_, index) =>
            report(where, text, index, `opens or renames all of ${to.namespace}. Write ${to.namespace}.Module where you use it.`),
          );
        }
      }

      if (from.example) {
        const other = code.match(/\bexamples\/([\w-]+)/);
        if (other && other[1] !== from.example)
          report(where, code, other.index, `names examples/${other[1]}, which is another app.`);
        const data = code.match(/\bdata\/([\w-]+)\.sqlite/);
        if (data && data[1] !== from.example)
          report(where, code, data.index, `keeps its data in ${data[0]}. Name it data/${from.example}.sqlite, or two apps share one database.`);
      }

      if (from.isShared) {
        [...code.matchAll(/"node:|\bprocess\.env\b/g)].forEach((found) =>
          report(where, code, found.index, "uses Node in code that also runs in the browser."),
        );
        [...code.matchAll(/\bimport\.meta\b|"import",\s*"meta"/g)].forEach((found) =>
          report(where, code, found.index, "uses import.meta. The bundler writes the values of `.env` files there."),
        );
        each(conditionOnData, (_, index) =>
          report(where, text, index, "has a condition on page.data, which is made anew after every change. Read a `page->Page.select(…)`."),
        );
        if (!mayRunEffects.includes(where)) {
          const rest = withoutOnMount(text);
          [...rest.matchAll(/\bEffect\.run/g)].forEach((found) =>
            report(where, rest, found.index, "runs an effect outside View.onMount. It would start on the server and never stop."),
          );
        }
      }

      const withoutTemplates = text.replace(/`(?!new\b)[^`]*`/g, (found) => found.replace(/[^\n]/g, " "));
      for (const [value, index] of moduleValues(withoutTemplates)) {
        const found = value.match(keepsState);
        if (found)
          report(where, text, index + found.index, `keeps "${found[0].replace(/^=\s*/, "")}" at module level. Every request of the server would share it.`);
      }

      if (from.domain?.includes(basename(file).replace(/\.resi?$/, ""))) {
        each(/\b([A-Z]\w*)\.(?=\w)|(%raw|@module|\bexternal\b)/g, (found, index) => {
          const name = found[1] ?? found[2];
          if (!allowedInDomain.includes(name) && !from.domain.includes(name))
            report(where, text, index, `uses ${name}. A domain module takes everything it needs as arguments.`);
        });
      }
    }
  }

  /* Xote Live is for any app, so it does not speak of one, not in comments either. */
  const appWords = packages.filter(({ path }) => !path.startsWith("live/")).map(({ namespace }) => namespace);
  for (const { sources, tests } of packages.filter(({ path }) => path.startsWith("live/"))) {
    for (const file of [...sources, ...tests]) {
      const text = readFileSync(file, "utf8");
      const found = text.match(new RegExp(`\\b(${appWords.join("|")}|tickets?)\\b`, "i"));
      if (found) report(relative(root, file), text, found.index, `speaks of "${found[0]}". Xote Live does not know the app.`);
    }
  }

  /* Contexts may share a database, and not each other's tables. */
  const servers = packages.filter(({ context, isShared }) => context && !isShared);
  const textOf = ({ sources }) => sources.map((file) => readFileSync(file, "utf8")).join("\n");
  for (const owner of servers) {
    for (const [, table] of textOf(owner).matchAll(/CREATE TABLE (\w+)/g)) {
      for (const other of servers.filter((server) => server !== owner)) {
        if (new RegExp(`\\b(FROM|JOIN|INTO|UPDATE|REFERENCES)\\s+${table}\\b`).test(textOf(other)))
          report(other.path, "", 0, `uses the table "${table}" of ${owner.path}.`);
      }
    }
  }
  return problems;
};

/* `modules` are the files the bundler put in, `code` is what it wrote. */
export const bundleProblems = (root, { modules, code }) => {
  const shared = packagesOf(root).filter(({ isShared }) => isShared);
  const isAllowed = (file) =>
    shared.some(({ path }) => file.startsWith(`${path}/src/`)) ||
    /^node_modules\/(xote|rescript-signals|@rescript\/runtime)\//.test(file);
  return [
    ...modules.filter((file) => !isAllowed(file)).map((file) => `The client bundle contains ${file}.`),
    ...serverOnlyText
      .filter((text) => text.test(code))
      .map((text) => `The client bundle contains ${text}, which only server code has.`),
  ];
};

export const readBundle = (directory) => ({
  modules: JSON.parse(readFileSync(join(directory, "modules.json"), "utf8")),
  code: readFileSync(join(directory, "client.js"), "utf8"),
});

if (process.argv[1] === import.meta.filename) {
  const root = resolve(import.meta.dirname, "..");
  const problems = boundaryProblems(root);
  for (const { path } of clientsOf(root)) {
    if (!existsSync(join(root, path, "dist/client.js"))) {
      console.error(`There is no client bundle in ${path}/dist to check. Run \`npm run build\` first.`);
      process.exit(1);
    }
    const bundle = readBundle(join(root, path, "dist"));
    problems.push(...bundleProblems(root, bundle));
    console.log(`Read the client bundle of ${path}: ${bundle.modules.length} modules.`);
  }
  const packages = packagesOf(root);
  console.log(`Checked the sources of ${packages.map(({ path }) => path).join(", ")}.`);
  console.log(`Modules with rules: ${packages.flatMap(({ domain, namespace }) => (domain ?? []).map((name) => `${namespace}.${name}`)).join(", ")}.`);
  problems.forEach((problem) => console.error(problem));
  if (problems.length > 0) process.exit(1);
  console.log("Boundaries hold, and no bundle has a module of a server.");
}
