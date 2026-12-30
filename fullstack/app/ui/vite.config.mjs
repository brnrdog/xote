/* Bundles the browser's `main`. `dist/modules.json` lists what went into the
   bundle, for `scripts/check-boundaries.mjs`. */
import { copyFileSync } from "node:fs";
import { relative, resolve } from "node:path";

const here = import.meta.dirname;
const root = resolve(here, "../..");

export default {
  root: here,
  logLevel: "warn",
  build: {
    outDir: resolve(here, "dist"),
    emptyOutDir: true,
    rollupOptions: {
      input: resolve(here, "src/Browser.res.mjs"),
      output: { entryFileNames: "client.js", codeSplitting: false },
    },
  },
  plugins: [
    {
      name: "list-modules",
      generateBundle(_, bundle) {
        const modules = Object.values(bundle).flatMap((chunk) => Object.keys(chunk.modules ?? {}));
        this.emitFile({
          type: "asset",
          fileName: "modules.json",
          source: JSON.stringify(modules.map((id) => relative(root, id)).sort(), null, 2),
        });
      },
      closeBundle() {
        copyFileSync(resolve(here, "src/app.css"), resolve(here, "dist/app.css"));
      },
    },
  ],
};
