#!/bin/bash
# Build the SQLite command-line shell as a signed HAP native library.
#
# P1 of docs/tasks/runtime-subprocess-roadmap.md: a single-process third-party
# tool, usable from Emacs via call-process/process-file, not from ash (the
# shell cannot exec an app-private stub).
#
# Usage: ARCH=aarch64 scripts/build-ohos-sqlite3-cli.sh
# Env:
#   THIRD_PARTY_STUB_DIR   stub output (default build/native-exec/<arch>)
#   THIRD_PARTY_LIB_DIR    HAP lib output (default app/entry/libs/<abi>)
#   THIRD_PARTY_MANIFEST   JSONL manifest fragment
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
. "$REPO/scripts/env.sh"
ARCH=${ARCH:-aarch64}
N=$CT/sdk/default/openharmony/native

case "$ARCH" in
  aarch64) TARGET=aarch64-linux-ohos; ABI=arm64-v8a ;;
  x86_64)  TARGET=x86_64-linux-ohos;  ABI=x86_64 ;;
  *) echo "unsupported ARCH: $ARCH" >&2; exit 2 ;;
esac

STUB_DIR=${THIRD_PARTY_STUB_DIR:-$BUILD_ROOT/native-exec/$ARCH}
LIB_DIR=${THIRD_PARTY_LIB_DIR:-$REPO/app/entry/libs/$ABI}
MANIFEST=${THIRD_PARTY_MANIFEST:-$BUILD_ROOT/native-exec/$ARCH.sqlite3.manifest.jsonl}

read -r VER SHA < <(python3 - "$REPO/third_party/versions.json" <<'PY'
import json, sys
e = json.load(open(sys.argv[1]))["sqlite3"]
print(e["version"], e["sha256"])
PY
)
ARCHIVE=$REPO/third_party/src/sqlite-amalgamation-3540100.zip
[ -f "$ARCHIVE" ] || { echo "missing $ARCHIVE" >&2; exit 1; }
if [ "$(sha256sum "$ARCHIVE" | awk '{print $1}')" != "$SHA" ]; then
  echo "sqlite archive checksum mismatch: $ARCHIVE" >&2
  exit 1
fi

WORK=$BUILD_ROOT/sqlite3-cli/$VER-$ARCH
SRC=$WORK/sqlite-amalgamation-3540100
STAMP=$WORK/.stamp
LIB=$LIB_DIR/libohos_exec_sqlite3.so
mkdir -p "$WORK" "$STUB_DIR" "$LIB_DIR"

WANT=$( { sha256sum "$ARCHIVE"; } | sha256sum | awk '{print $1}')
if [ "${SQLITE3_CLI_REBUILD:-0}" = 1 ] \
   || [ ! -f "$LIB" ] \
   || [ "$(cat "$STAMP" 2>/dev/null || true)" != "$WANT" ]; then
  rm -rf "$SRC"
  unzip -q "$ARCHIVE" -d "$WORK"
  echo "== build sqlite3 shell $VER for $ARCH"
  ( cd "$SRC"
    "$N/llvm/bin/clang" --target="$TARGET" --sysroot="$N/sysroot" \
      -O2 -s -static \
      -DSQLITE_THREADSAFE=0 -DSQLITE_OMIT_LOAD_EXTENSION \
      -DSQLITE_ENABLE_FTS5 -DSQLITE_ENABLE_RTREE \
      -o "$WORK/sqlite3" shell.c sqlite3.c -lm )
  cp -f "$WORK/sqlite3" "$LIB"
  chmod 644 "$LIB"
  echo "$WANT" > "$STAMP"
fi

case "$ARCH" in
  aarch64) MACHINE=AArch64 ;;
  x86_64)  MACHINE=X86-64 ;;
esac
if ! "$N/llvm/bin/llvm-readelf" -h "$LIB" | grep -q "$MACHINE"; then
  echo "sqlite3 binary has the wrong architecture" >&2
  exit 1
fi

printf 'OHOS-BUNDLE/1\nlibohos_exec_sqlite3.so\n' > "$STUB_DIR/sqlite3"
chmod 755 "$STUB_DIR/sqlite3"
: > "$MANIFEST"
printf '{"name":"sqlite3","lib":"libohos_exec_sqlite3.so","linkage":"static","third_party":true}\n' >> "$MANIFEST"

echo "sqlite3: $LIB ($(stat -c %s "$LIB") bytes)"
