#!/bin/sh
# Compiles the fine-grained @xote.component ppx to a native binary using the
# system OCaml compiler. ReScript 12 hands a ppx an OCaml 4.06 parsetree;
# ppx.ml vendors those exact AST types, so the only build dependency is
# ocamlopt (any recent OCaml works — tested with 4.14).
#
# Usage: build.sh [output-path] [ocamlopt-flag...]
#   output-path is relative to this directory. It defaults to the binary that
#   the ./ppx launcher prefers over the shipped ones: bin/ppx-local.exe, or
#   ppx.exe on Windows, where there is no launcher.
#   CI passes bin/ppx-<platform>-<arch>.exe to produce the prebuilt binaries
#   shipped in the npm package.
set -e
cd "$(dirname "$0")"
case "$(uname -s)" in
  MINGW* | MSYS* | CYGWIN*) default=ppx.exe ;;
  *) default=bin/ppx-local.exe ;;
esac
out="${1:-$default}"
[ $# -gt 0 ] && shift
mkdir -p "$(dirname "$out")"
ocamlopt -w -a-31 "$@" ast.ml ppx.ml -o "$out"
rm -f ast.cmi ast.cmx ast.o ppx.cmi ppx.cmx ppx.o
echo "built $(pwd)/$out"
