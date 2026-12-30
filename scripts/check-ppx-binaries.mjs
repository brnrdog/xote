/* prepublishOnly guard: refuse to publish a tarball without the prebuilt ppx
 * binaries. They exist only in the release workflow (built per-platform and
 * downloaded into ppx/bin/), so a manual `npm publish` from a dev checkout
 * would otherwise silently ship a package where every consumer without an
 * OCaml toolchain has no working ppx. No install script runs to repair file
 * modes either, so what has to be executable is checked here too. */
import { existsSync, statSync } from 'node:fs';

const unix = [
  'ppx/ppx',
  ...['linux-x64', 'linux-arm64', 'darwin-x64', 'darwin-arm64'].map(t => `ppx/bin/ppx-${t}.exe`),
];
const isEmpty = p => !existsSync(p) || statSync(p).size === 0;

const problems = [
  ...[...unix, 'ppx/ppx.exe'].filter(isEmpty).map(p => `${p} is missing`),
  ...unix.filter(p => !isEmpty(p) && (statSync(p).mode & 0o111) === 0).map(p => `${p} is not executable`),
];

if (problems.length > 0) {
  console.error(
    `xote: refusing to publish without working ppx binaries (${problems.join(', ')}).\n` +
      'Publish via .github/workflows/release.yml, which builds them per platform and puts them in place.',
  );
  process.exit(1);
}
console.log('xote: all prebuilt ppx binaries present.');
