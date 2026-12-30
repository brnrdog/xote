/* The boundaries the compiler does not keep. It already refuses a package that
   is not in `dependencies`; this script says which may be there, and more.

   It reads source text, so it catches mistakes, not somebody who hides one.
   `tests/boundaries_test.mjs` plants a violation of every rule. */
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { basename, join, relative, resolve } from "node:path";

/* Modules with business rules: only data and these standard modules. */
const domainModules = ["contexts/ticketing/shared/src/Ticket.res", "contexts/accounts/shared/src/User.res"];
const allowedInDomain = ["Array", "String", "Option", "Result", "Int", "Float", "Dict", "Math"];

/* Runs in the browser only, for as long as the page: its effects may stay. */
const mayRunEffects = ["kit/shared/src/Client.res"];

/* In no bundle: only the server's sources have a reason to contain them. */
const serverOnlyText = [/CREATE TABLE/, /scrypt/, /password_hash/, /["'`]node:/];

const readJson = (path) => JSON.parse(readFileSync(path, "utf8"));

const filesIn = (directory) =>
  existsSync(directory)
    ? readdirSync(directory, { recursive: true })
        .filter((name) => /\.resi?$/.test(name))
        .map((name) => join(directory, name))
    : [];

const packagesOf = (root) =>
  ["kit", "app", ...readdirSync(join(root, "contexts")).map((name) => `contexts/${name}`)]
    .filter((group) => existsSync(join(root, group)))
    .flatMap((group) => readdirSync(join(root, group)).map((name) => `${group}/${name}`))
    .filter((path) => existsSync(join(root, path, "rescript.json")))
    .map((path) => {
      const config = readJson(join(root, path, "rescript.json"));
      const sources = filesIn(join(root, path, "src"));
      return {
        path,
        name: config.name,
        namespace: config.namespace,
        dependencies: config.dependencies ?? [],
        public: config.sources[0].public,
        modules: [...new Set(sources.map((file) => basename(file).replace(/\.resi?$/, "")))],
        sources,
        /* "server" and "testing" packages never reach a browser. */
        isShared: path.endsWith("/shared") || path === "app/ui",
        context: path.match(/^contexts\/([^/]+)/)?.[1],
      };
    });

const mayDependOn = (from, to) => {
  if (from.isShared && !to.isShared) return "code for the browser cannot depend on server or test code";
  if (from.context && to.context && from.context !== to.context)
    return "contexts do not know each other; connect them in app/server/src/Wiring.res or app/ui/src/App.res";
  if (from.path.startsWith("kit/") && !to.path.startsWith("kit/")) return "the kit does not know the app";
  if (from.context && to.path.startsWith("app/")) return "a context does not know the app";
  return undefined;
};

const withoutComments = (text) => text.replace(/\/\*[^]*?\*\/|\/\/.*/g, (found) => found.replace(/[^\n]/g, " "));
const withoutStrings = (text) => text.replace(/"(?:\\.|[^"\\])*"/g, '""');

/* Blanks the arguments of every `View.onMount(...)`. */
const withoutOnMount = (text) => {
  let start;
  while ((start = text.indexOf("View.onMount(")) >= 0) {
    let end = start + "View.onMount(".length;
    for (let depth = 1; depth > 0 && end < text.length; end++) {
      if (text[end] === "(") depth++;
      if (text[end] === ")") depth--;
    }
    text = text.slice(0, start) + text.slice(start, end).replace(/[^\n]/g, " ") + text.slice(end);
  }
  return text;
};

/* The text outside every function and block, `module X = { ... }` excepted. */
const moduleLevel = (text) => {
  const stack = [];
  let out = "";
  for (let i = 0; i < text.length; i++) {
    const char = text[i];
    if ("})]".includes(char)) stack.pop();
    if (stack.every((isModule) => isModule)) out += char;
    else if (char === "\n") out += "\n";
    if ("{([".includes(char)) stack.push(char === "{" && /\bmodule \w+(\s*:[^={]*)?\s*=\s*$/.test(text.slice(0, i)));
  }
  return out;
};

export const boundaryProblems = (root) => {
  const packages = packagesOf(root);
  const problems = [];
  const report = (where, text, index, message) =>
    problems.push(`${where}${text ? `:${text.slice(0, index).split("\n").length}` : ""}  ${message}`);

  for (const from of packages) {
    for (const name of from.dependencies) {
      const to = packages.find((other) => other.name === name);
      const problem = to && mayDependOn(from, to);
      if (problem) report(`${from.path}/rescript.json`, "", 0, `depends on "${name}", but ${problem}.`);
    }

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

      if (from.isShared) {
        [...code.matchAll(/"node:|\bprocess\.env\b/g)].forEach((found) =>
          report(where, code, found.index, "uses Node in code that also runs in the browser."),
        );
        if (!mayRunEffects.includes(where)) {
          const rest = withoutOnMount(text);
          [...rest.matchAll(/\bEffect\.run/g)].forEach((found) =>
            report(where, rest, found.index, "runs an effect outside View.onMount. It would start on the server and never stop."),
          );
        }
      }

      const top = moduleLevel(text);
      [...top.matchAll(/^\s*let [^\n]*?=(?:(?!=>|\n\s*let ).)*?\b((?:Signal|Computed|Async|Resource|Map|Set|Dict)\.make|ref)\(/gms)].forEach((found) =>
        report(where, top, found.index + found[0].length, `keeps a ${found[1]}(...) at module level. Every request of the server would share it.`),
      );

      if (domainModules.includes(where)) {
        each(/\b([A-Z]\w*)\.(?=\w)|(%raw|@module|\bexternal\b)/g, (found, index) => {
          const name = found[1] ?? found[2];
          if (!allowedInDomain.includes(name))
            report(where, text, index, `uses ${name}. A domain module takes everything it needs as arguments.`);
        });
      }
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
  modules: readJson(join(directory, "modules.json")),
  code: readFileSync(join(directory, "client.js"), "utf8"),
});

if (process.argv[1] === import.meta.filename) {
  const root = resolve(import.meta.dirname, "..");
  if (!existsSync(join(root, "app/ui/dist/client.js"))) {
    console.error("There is no client bundle to check. Run `npm run build` first.");
    process.exit(1);
  }
  const bundle = readBundle(join(root, "app/ui/dist"));
  const problems = [...boundaryProblems(root), ...bundleProblems(root, bundle)];
  problems.forEach((problem) => console.error(problem));
  if (problems.length > 0) process.exit(1);
  console.log(`Boundaries hold. The client bundle has ${bundle.modules.length} modules and no server code.`);
}
