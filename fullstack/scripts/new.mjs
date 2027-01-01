/* `npm run new <name>`: makes `examples/<name>`, an app that runs, out of the guestbook
   in `examples/minimal`. `npm run new <name> lunch` starts from the poll, which has
   sign-in and storage.

   It copies the files and puts the new name where the old one was. What it writes is
   yours to change: nothing reads it again, and no template has to be kept up to date. */
import { spawnSync } from "node:child_process";
import { existsSync, mkdirSync, readdirSync, readFileSync, statSync, writeFileSync } from "node:fs";
import { basename, dirname, join, resolve } from "node:path";
import { packagesOf } from "./packages.mjs";

const sources = ["minimal", "lunch"];

/* "todo-list" is `TodoList` in code. */
const capital = (name) => name.replace(/(^|-)(\w)/g, (_, __, letter) => letter.toUpperCase());

/* Not what Git ignores: packages, builds and what the compiler writes. */
const filesIn = (directory) =>
  readdirSync(directory, { recursive: true }).filter(
    (file) => !/(^|\/)(node_modules|lib|dist)(\/|$)|\.res\.mjs$/.test(file) && statSync(join(directory, file)).isFile(),
  );

/* Modules that code can name without saying where they come from. */
const modulesIn = (directory) =>
  existsSync(directory)
    ? readdirSync(directory)
        .filter((file) => /\.resi?$/.test(file))
        .map((file) => basename(file).replace(/\.resi?$/, "").replace(/^Stdlib_/, ""))
    : [];

const problemWith = (root, name, from, old) => {
  if (!sources.includes(from)) return `There is no "${from}" to start from. Say one of: ${sources.join(", ")}.`;
  if (!/^[a-z][a-z0-9]*(-[a-z][a-z0-9]*)*$/.test(name ?? ""))
    return "Say a name, in small letters, digits and dashes: `npm run new todo-list`.";
  if (existsSync(join(root, "examples", name))) return `examples/${name} is there already.`;
  const packages = packagesOf(root);
  const taken = [name, `${name}-server`].find(
    (name) => packages.some((other) => other.name === name) || existsSync(join(root, "node_modules", name)),
  );
  if (taken) return `There is a package "${taken}" already. Choose another name.`;
  const ownModules = packages.filter(({ example }) => example === from).flatMap(({ modules }) => modules);
  const modules = [
    ...modulesIn(join(root, "node_modules/@rescript/runtime/lib/ocaml")),
    ...modulesIn(join(root, "node_modules/xote/src")),
    ...ownModules.filter((module) => module !== capital(old)),
    "Live",
  ];
  if (modules.includes(capital(name))) return `There is a module ${capital(name)} already. Choose another name.`;
  return undefined;
};

/* Returns what is wrong, or writes the app. Does not install it. */
export const makeApp = (root, name, from = "minimal") => {
  const old = packagesOf(root).find(({ path }) => path === `examples/${from}/shared`)?.name;
  const problem = problemWith(root, name, from, old);
  if (problem) return problem;

  const rename = (text) =>
    text
      .replaceAll(`examples/${from}`, `examples/${name}`)
      .replaceAll(capital(old), capital(name))
      .replaceAll(old, name);
  const source = join(root, "examples", from);
  for (const file of filesIn(source)) {
    const target = join(root, "examples", name, rename(file));
    mkdirSync(dirname(target), { recursive: true });
    writeFileSync(target, rename(readFileSync(join(source, file), "utf8")));
  }

  /* As text, so that the rest of the file stays as it is. */
  const config = join(root, "rescript.json");
  const text = readFileSync(config, "utf8");
  writeFileSync(
    config,
    text.replace(/("dependencies": \[[^\]]*?)(\s*\])/, `$1,\n    "${name}",\n    "${name}-server"$2`),
  );
  return undefined;
};

if (process.argv[1] === import.meta.filename) {
  const root = resolve(import.meta.dirname, "..");
  const [name, from] = process.argv.slice(2);
  const problem = makeApp(root, name, from);
  if (problem) {
    console.error(problem);
    process.exit(1);
  }
  console.log(`Wrote examples/${name}, and its two packages into rescript.json:`);
  filesIn(join(root, "examples", name)).forEach((file) => console.log(`  ${file}`));
  const { status } = spawnSync("npm", ["install", "--no-audit", "--no-fund"], { cwd: root, stdio: "inherit" });
  if (status !== 0) {
    console.error("The files are there, but `npm install` failed. Run it again.");
    process.exit(1);
  }
  console.log(`\nIt runs as it is. Start it, and change it while it runs:\n\n  npm run dev ${name}\n`);
}
