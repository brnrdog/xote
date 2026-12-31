/* Finds the packages: every directory with a `rescript.json` that `workspaces` in
   `package.json` names. The build, the check and the tests all go by this list,
   so a package that is there cannot be left out of one of them. */
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { basename, join } from "node:path";

const readJson = (path) => JSON.parse(readFileSync(path, "utf8"));

const filesIn = (directory) =>
  existsSync(directory)
    ? readdirSync(directory, { recursive: true })
        .filter((name) => /\.resi?$/.test(name))
        .map((name) => join(directory, name))
    : [];

/* In a pattern such as `kit/*`, a star is one directory. */
const expand = (root, pattern) =>
  pattern.split("/").reduce(
    (paths, part) =>
      part !== "*"
        ? paths.map((path) => join(path, part))
        : paths.flatMap((path) =>
            existsSync(join(root, path))
              ? readdirSync(join(root, path), { withFileTypes: true })
                  .filter((entry) => entry.isDirectory() && entry.name !== "node_modules")
                  .map((entry) => join(path, entry.name))
              : [],
          ),
    [""],
  );

export const packagesOf = (root) =>
  readJson(join(root, "package.json"))
    .workspaces.flatMap((pattern) => expand(root, pattern))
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
        tests: filesIn(join(root, path, "tests")).filter((file) => file.endsWith("_test.res")),
        /* The modules with business rules, in the package's own `package.json`. */
        domain: readJson(join(root, path, "package.json")).domain,
        /* "server" and "testing" packages never reach a browser. */
        isShared: path.endsWith("/shared") || path === "app/ui",
        isClient: existsSync(join(root, path, "vite.config.mjs")),
        context: path.match(/^contexts\/([^/]+)/)?.[1],
        example: path.match(/^examples\/([^/]+)/)?.[1],
      };
    });

/* The packages with a browser's `main`. */
export const clientsOf = (root) => packagesOf(root).filter(({ isClient }) => isClient);

export const examplesOf = (root) => [...new Set(packagesOf(root).flatMap(({ example }) => example ?? []))];

/* What the compiler has to be told by hand, and would not miss. */
export const setupProblems = (root) => {
  const packages = packagesOf(root);
  const compiled = readJson(join(root, "rescript.json")).dependencies;
  const twice = packages.filter(
    (one) => packages.find(({ name, namespace }) => name === one.name || namespace === one.namespace) !== one,
  );
  if (twice.length > 0)
    return twice.map(({ path }) => `${path} has a name or a namespace that another package has. Rename it in its package.json and rescript.json.`);
  return [
    ...packages
      .filter(({ name }) => !compiled.includes(name))
      .map(({ name, path }) => `${path} is not compiled. Add "${name}" to the \`dependencies\` in rescript.json.`),
    ...compiled
      .filter((name) => !packages.some((other) => other.name === name))
      .map((name) => `rescript.json names "${name}", and no package has that name.`),
    ...packages
      .filter(({ name, path }) => readJson(join(root, path, "package.json")).name !== name)
      .map(({ path }) => `${path} has one name in package.json and another in rescript.json.`),
    ...packages
      .filter(({ name }) => compiled.includes(name) && !existsSync(join(root, "node_modules", name)))
      .map(({ name }) => `"${name}" is not linked yet. Run \`npm install\`.`),
  ];
};
