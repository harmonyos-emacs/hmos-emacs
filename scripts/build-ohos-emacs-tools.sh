#!/bin/bash
# Package the Emacs-provided command-line tools (etags/ebrowse).
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/scripts/env.sh"
ABI=${ABI:-arm64-v8a}
case "$ABI" in
  arm64-v8a) ABI_DIR=arm64-v8a; EMACS_ARCH=aarch64 ;;
  x86_64) ABI_DIR=x86_64; EMACS_ARCH=x86_64 ;;
  *) exit 2 ;;
esac
N=$CT/sdk/default/openharmony/native
BUILD=${EMACS_BUILD:-$ROOT/build/target/$EMACS_ARCH}
[ -f "$BUILD/lib-src/Makefile" ] || { echo "missing Emacs lib-src build: $BUILD" >&2; exit 1; }
make -C "$BUILD/lib-src" etags ebrowse >/dev/null
LIB=${THIRD_PARTY_LIB_DIR:-$ROOT/app/entry/libs/$ABI_DIR}
STUB=${THIRD_PARTY_STUB_DIR:-$BUILD_ROOT/native-exec/$ABI_DIR}
MAN=${THIRD_PARTY_MANIFEST:-$BUILD_ROOT/native-exec/$ABI_DIR.emacs-tools.manifest.jsonl}
mkdir -p "$LIB" "$STUB"
: > "$MAN"
for tool in etags ebrowse; do
  src=$BUILD/lib-src/$tool
  [ -x "$src" ] || { echo "missing $src" >&2; exit 1; }
  "$N/llvm/bin/llvm-strip" "$src" -o "$LIB/libohos_exec_$tool.so"
  chmod 644 "$LIB/libohos_exec_$tool.so"
  printf 'OHOS-BUNDLE/1\nlibohos_exec_%s.so\n' "$tool" > "$STUB/$tool"
  chmod 755 "$STUB/$tool"
  printf '{"name":"%s","lib":"libohos_exec_%s.so","linkage":"dynamic","third_party":false}\n' "$tool" "$tool" >> "$MAN"
done
echo "emacs tools: $LIB/libohos_exec_etags.so, $LIB/libohos_exec_ebrowse.so"
