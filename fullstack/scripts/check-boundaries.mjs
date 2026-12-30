/* The boundaries the compiler does not keep. It already refuses a package that
   is not in `dependencies`; this script says which may be there, and more.

   It reads source text, so it catches mistakes, not somebody who hides one.
   It does not see types, so not a module-level record with a `mutable` field.
   `tests/boundaries_test.mjs` plants a violation of every rule. */
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { basename, dirname, join, relative, resolve } from "node:path";

/* Modules with business rules: only data, these standard modules, and each other
   within a context. */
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
        dependencies: [...(config.dependencies ?? []), ...(config["dev-dependencies"] ?? [])],
        public: config.sources[0].public,
        modules: [...new Set(sources.map((file) => basename(file).replace(/\.resi?$/, "")))],
        sources,
        /* "server" and "testing" packages never reach a browser. */
        isShared: path.endsWith("/shared") || path === "app/ui",
        context: path.match(/^contexts\/([^/]+)/)?.[1],
      };
    });

const mayDependOn = (from, to) => {
  /* For tests only. The compiler keeps `src` out of `dev-dependencies`. */
  if (to.path === "kit/testing") return undefined;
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

/* Every module-level value, without the bodies of functions in it: `[text, index]`.
   Blocks after `module X =` count as module level. */
const moduleValues = (text) => {
  const values = [];
  const close = { "(": ")", "[": "]", "{": "}" };
  /* Copies an expression, blanking everything after a `=>` in it. */
  const expression = (start) => {
    let out = "";
    let i = start;
    const stack = [];
    let skipping = -1;
    for (; i < text.length; i++) {
      const char = text[i];
      if (char === "(") {
        const end = closing(text, i);
        if (/^\s*(:[^=]*)?=>/.test(text.slice(end))) {
          out += text.slice(i, end).replace(/[^\n]/g, " ");
          i = end - 1;
          continue;
        }
      }
      if (stack.length === 0 && /\n/.test(char) && /^\n\s*(let|type|module|open|include|external|exception|@|%%|}|$)/.test(text.slice(i))) break;
      if (close[char]) stack.push(close[char]);
      else if (char === stack.at(-1)) {
        stack.pop();
        if (stack.length < skipping) skipping = -1;
      } else if (")]}".includes(char)) break;
      if (skipping >= 0 && char === "," && stack.length === skipping) skipping = -1;
      if (skipping < 0 && text.startsWith("=>", i)) skipping = stack.length;
      out += skipping >= 0 ? " " : char;
    }
    return [out, i];
  };
  for (let i = 0; i < text.length; ) {
    const found = text.slice(i).match(/^let\s+(?:rec\s+)?(?:\w+|\([^)]*\)|\{[^}]*\})(?:\s*:(?:(?!=[^>])[^])*?)?\s*=(?!>)/);
    if (found && !/\w/.test(text[i - 1] ?? "")) {
      const [value, end] = expression(i + found[0].length);
      values.push([value, i + found[0].length]);
      i = end;
    } else if (/^type\s/.test(text.slice(i, i + 5)) && !/\w/.test(text[i - 1] ?? "")) {
      i = expression(i)[1];
    } else i++;
  }
  return values;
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

      for (const [value, index] of moduleValues(text.replace(/`[^`]*`/g, (found) => found.replace(/[^\n]/g, " ")))) {
        const found = value.match(/\b(?:Signal|Computed|Async|Resource|Map|Set|WeakMap|Dict|Array)\.make\b|\bref\(|\bdict\{\s*\}|^\s*\[\s*\]/);
        if (found)
          report(where, text, index + found.index, `keeps "${found[0].trim()}" at module level. Every request of the server would share it.`);
      }

      if (domainModules.includes(where)) {
        each(/\b([A-Z]\w*)\.(?=\w)|(%raw|@module|\bexternal\b)/g, (found, index) => {
          const name = found[1] ?? found[2];
          const isNeighbour = domainModules.includes(join(dirname(where), `${name}.res`));
          if (!allowedInDomain.includes(name) && !isNeighbour)
            report(where, text, index, `uses ${name}. A domain module takes everything it needs as arguments.`);
        });
      }
    }
  }

  /* The kit is for any app, so it does not speak of this one, not in comments either. */
  const appWords = packages.filter(({ path }) => !path.startsWith("kit/")).map(({ namespace }) => namespace);
  for (const { path } of packages.filter(({ path }) => path.startsWith("kit/"))) {
    for (const file of filesIn(join(root, path))) {
      const text = readFileSync(file, "utf8");
      const found = text.match(new RegExp(`\\b(${appWords.join("|")}|tickets?)\\b`, "i"));
      if (found && !file.includes("/lib/")) report(relative(root, file), text, found.index, `speaks of "${found[0]}". The kit does not know the app.`);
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
