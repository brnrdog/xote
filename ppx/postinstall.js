#!/usr/bin/env node
/* Does nothing. Up to 7.3 this was the npm install script that put the ppx
 * binary in place, and the docs told people whose package manager skipped it
 * to run it by hand. `ppx/ppx` now picks the binary itself, so this file only
 * keeps those commands from failing. Delete it in the next major release. */
'use strict';

console.log('xote: ppx/postinstall.js is no longer needed, the ppx works without it. You can remove this command.');
