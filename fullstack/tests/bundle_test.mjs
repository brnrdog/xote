/* What Xote Live's Vite configuration builds, Xote Live's server can serve. */
import assert from "node:assert/strict";
import { mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { after, test } from "node:test";
import { build } from "vite";
import * as Assets from "../live/server/src/Assets.res.mjs";
import { clientBundle } from "../live/server/vite.mjs";

const directory = mkdtempSync(join(tmpdir(), "bundle-"));
after(() => rmSync(directory, { recursive: true }));

test("an image that a script imports is a file of its own, at the address it was given", async () => {
  mkdirSync(join(directory, "src"));
  mkdirSync(join(directory, "public"));
  writeFileSync(join(directory, "src/tiny.png"), "not really a picture");
  writeFileSync(join(directory, "public/icon.svg"), "<svg/>");
  writeFileSync(join(directory, "src/main.mjs"), 'import tiny from "./tiny.png"; globalThis.picture = tiny;');
  await build({ ...clientBundle({ directory, script: "src/main.mjs" }), configFile: false, logLevel: "silent" });
  const { serve } = Assets.load(join(directory, "dist"));
  const get = async (path) => {
    const response = serve(new Request(`http://app${path}`));
    return [response.status, await response.text()];
  };
  const [, script] = await get("/assets/client.js");
  assert.doesNotMatch(script, /data:/);
  const [address] = script.match(/\/assets\/tiny-[\w-]+\.png/);
  assert.deepEqual(await get(address), [200, "not really a picture"]);
  assert.deepEqual(await get("/assets/icon.svg"), [200, "<svg/>"]);
  assert.equal((await get("/assets/modules.json"))[0], 404);
});
