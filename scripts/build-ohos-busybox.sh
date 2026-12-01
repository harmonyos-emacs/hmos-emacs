#!/bin/bash
# Build busybox for aarch64-linux-ohos and install it as a signed HAP
# native library plus runtime/libexec applet stubs.
#
# busybox is a single static multi-call binary.  The loader maps it from
# libs/<abi>/libohos_exec_busybox.so (file-backed executable pages only);
# each applet name is a stub pointing at that library.  The shell is built
# with FEATURE_SH_STANDALONE / FEATURE_PREFER_APPLETS so it runs applets
# in-process instead of trying to exec an app-private file.
#
# Usage: ARCH=aarch64 scripts/build-ohos-busybox.sh
# Env:
#   BUSYBOX_STUB_DIR   stub output (default build/native-exec/<arch>)
#   BUSYBOX_LIB_DIR    HAP lib output (default app/entry/libs/<abi>)
#   BUSYBOX_MANIFEST   JSONL manifest fragment
#   BUSYBOX_REBUILD=1  force a rebuild even when the stamp matches
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
. "$REPO/scripts/env.sh"
ARCH=${ARCH:-aarch64}
N=$CT/sdk/default/openharmony/native
COMPAT=$REPO/app/native-exec/busybox-compat
CONFIG=$REPO/app/native-exec/busybox-ohos.config
PATCH_DIR=$REPO/third_party/busybox/patches

case "$ARCH" in
  aarch64) TARGET=aarch64-linux-ohos; ABI=arm64-v8a; BBARCH=arm64 ;;
  x86_64)  TARGET=x86_64-linux-ohos;  ABI=x86_64;    BBARCH=x86_64 ;;
  *) echo "unsupported ARCH: $ARCH" >&2; exit 2 ;;
esac

STUB_DIR=${BUSYBOX_STUB_DIR:-$BUILD_ROOT/native-exec/$ARCH}
LIB_DIR=${BUSYBOX_LIB_DIR:-$REPO/app/entry/libs/$ABI}
MANIFEST=${BUSYBOX_MANIFEST:-$BUILD_ROOT/native-exec/$ARCH.busybox.manifest.jsonl}

read -r VER SHA < <(python3 - "$REPO/third_party/versions.json" <<'PY'
import json, sys
e = json.load(open(sys.argv[1]))["busybox"]
print(e["version"], e["sha256"])
PY
)
ARCHIVE=$REPO/third_party/src/busybox-$VER.tar.bz2
[ -f "$ARCHIVE" ] || { echo "missing $ARCHIVE" >&2; exit 1; }
[ -f "$CONFIG" ] || { echo "missing $CONFIG" >&2; exit 1; }
[ -d "$COMPAT/linux" ] || { echo "missing $COMPAT/linux" >&2; exit 1; }
if [ "$(sha256sum "$ARCHIVE" | awk '{print $1}')" != "$SHA" ]; then
  echo "busybox archive checksum mismatch: $ARCHIVE" >&2
  exit 1
fi

WORK=$BUILD_ROOT/busybox/$VER-$ARCH
SRC=$WORK/busybox-$VER
STAMP=$WORK/.stamp
mkdir -p "$WORK" "$STUB_DIR" "$LIB_DIR"

# Stamp covers the archive, the checked-in config and the compatibility
# header, so any of them changing forces a rebuild.
WANT=$( { sha256sum "$ARCHIVE" "$CONFIG" "$COMPAT/linux/socket.h"
          find "$PATCH_DIR" -maxdepth 1 -name '*.patch' -print0 2>/dev/null \
            | sort -z | xargs -0 -r sha256sum; } \
        | sha256sum | awk '{print $1}')

"$N/llvm/bin/clang" --target="$TARGET" --sysroot="$N/sysroot" \
  -O2 -c -o "$WORK/compat.o" "$COMPAT/compat.c"
"$N/llvm/bin/llvm-ar" rcs "$WORK/libcompat.a" "$WORK/compat.o"

MAKE=(make -j"${JOBS:-$(nproc)}" ARCH="$BBARCH"
      CC="$N/llvm/bin/clang --target=$TARGET --sysroot=$N/sysroot"
      AR="$N/llvm/bin/llvm-ar" NM="$N/llvm/bin/llvm-nm"
      STRIP="$N/llvm/bin/llvm-strip" OBJCOPY="$N/llvm/bin/llvm-objcopy"
      HOSTCC=cc EXTRA_CFLAGS="-I$COMPAT" LDFLAGS="-L$WORK" \
      CONFIG_EXTRA_LDLIBS="compat")

if [ "${BUSYBOX_REBUILD:-0}" = 1 ] \
   || [ ! -x "$WORK/busybox-target" ] \
   || [ ! -d "$WORK/install" ] \
   || [ "$(cat "$STAMP" 2>/dev/null || true)" != "$WANT" ]; then
  rm -rf "$SRC" "$WORK/install"
  tar xjf "$ARCHIVE" -C "$WORK"
  if [ -d "$PATCH_DIR" ]; then
    for p in "$PATCH_DIR"/*.patch; do
      [ -e "$p" ] || continue
      patch -p1 -d "$SRC" < "$p"
    done
  fi
  cp -f "$CONFIG" "$SRC/.config"
  echo "== build busybox $VER for $ARCH"
  ( cd "$SRC" && "${MAKE[@]}" busybox )
  # Keep the target binary: "make install" may relink/strip in place.
  cp -f "$SRC/busybox" "$WORK/busybox-target"
  # install only generates applet links and busybox.links; it uses the same
  # target toolchain variables, so it never builds a host binary.
  ( cd "$SRC" && "${MAKE[@]}" install CONFIG_PREFIX="$WORK/install" >/dev/null )
  echo "$WANT" > "$STAMP"
fi

BIN=$WORK/busybox-target
[ -x "$BIN" ] || { echo "busybox build produced no binary" >&2; exit 1; }
[ -d "$WORK/install" ] || { echo "busybox install produced no applets" >&2; exit 1; }
case "$ARCH" in
  aarch64) MACHINE=AArch64 ;;
  x86_64)  MACHINE=X86-64 ;;
esac
if ! "$N/llvm/bin/llvm-readelf" -h "$BIN" | grep -q "$MACHINE"; then
  echo "busybox binary has the wrong architecture (expected $MACHINE)" >&2
  exit 1
fi
# Applet names come from the installed symlinks (bin/ and sbin/).
APPLETS=$WORK/install/busybox.applets
find "$WORK/install" -type l -printf '%f\n' | sort -u > "$APPLETS"
[ -s "$APPLETS" ] || { echo "no busybox applets found" >&2; exit 1; }

cp -f "$BIN" "$LIB_DIR/libohos_exec_busybox.so"
chmod 644 "$LIB_DIR/libohos_exec_busybox.so"
: > "$MANIFEST"

install_stub() {
  local name=$1
  [ -e "$STUB_DIR/$name" ] && return 0
  printf 'OHOS-BUNDLE/1\nlibohos_exec_busybox.so\n' > "$STUB_DIR/$name"
  chmod 755 "$STUB_DIR/$name"
  printf '{"name":"%s","lib":"libohos_exec_busybox.so","linkage":"static","applet":true}\n' \
    "$name" >> "$MANIFEST"
}

install_stub busybox
COUNT=1
while IFS= read -r name; do
  [ -n "$name" ] || continue
  [ "$name" = busybox ] && continue
  case "$name" in
    *[!A-Za-z0-9_.+-]*)
      # Skip applet names that are not plain file names (e.g. "[").
      continue
      ;;
  esac
  install_stub "$name"
  COUNT=$((COUNT + 1))
done < "$APPLETS"

echo "busybox: $LIB_DIR/libohos_exec_busybox.so ($(stat -c %s "$BIN") bytes)"
echo "busybox stubs: $COUNT in $STUB_DIR"
