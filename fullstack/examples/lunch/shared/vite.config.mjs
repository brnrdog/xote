import { clientBundle } from "xote-fullstack-server/vite.mjs";

export default clientBundle({
  directory: import.meta.dirname,
  script: "src/Main.res.mjs",
  style: "src/lunch.css",
});
