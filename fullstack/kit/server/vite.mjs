/* The Vite configuration that bundles an app for `Server.config.assets`.

   `script` is the browser's `main` and `style` a stylesheet, if there is one. Both
   are paths inside `directory`. It writes to `directory`/dist:
   - `client.js` and `client.css`, the names the server's document loads;
   - `modules.json`, the source files that went into the bundle, for a check. The
     server does not serve it.

   With `RELOAD_PAGES` in the environment, as `npm run dev` sets it, the script also
   reloads its page as soon as the server has another build. */
import { readFileSync } from "node:fs";
import { relative, resolve } from "node:path";

/* The address of the script names its build. The server calls that address
   immutable only while the build is the current one. */
const reloadPages = `setInterval(async () => {
  const response = await fetch(import.meta.url, { method: "HEAD", cache: "no-store" }).catch(() => {});
  if (response?.ok && !response.headers.get("cache-control").includes("immutable")) location.reload();
}, 500);`;

export const clientBundle = ({ directory, script, style }) => ({
  root: directory,
  logLevel: "warn",
  /* Where the server serves the files. All are at the top level of `dist`, and
     none is written into the script: the headers forbid `data:` addresses. */
  base: "/assets/",
  build: {
    outDir: resolve(directory, "dist"),
    emptyOutDir: true,
    assetsDir: "",
    assetsInlineLimit: 0,
    rollupOptions: {
      input: resolve(directory, script),
      output: {
        entryFileNames: "client.js",
        codeSplitting: false,
        banner: process.env.RELOAD_PAGES ? reloadPages : "",
      },
    },
  },
  plugins: [
    {
      name: "xote-client-bundle",
      /* No module imports the stylesheet, so `vite build --watch` has to be told. */
      buildStart() {
        if (style) this.addWatchFile(resolve(directory, style));
      },
      generateBundle(_, bundle) {
        const emit = (fileName, source) => this.emitFile({ type: "asset", fileName, source });
        const modules = Object.values(bundle).flatMap((chunk) => Object.keys(chunk.modules ?? {}));
        /* As seen from the directory the build is started in. */
        emit("modules.json", JSON.stringify(modules.map((id) => relative(process.cwd(), id)).sort(), null, 2));
        if (style) emit("client.css", readFileSync(resolve(directory, style)));
      },
    },
  ],
});
