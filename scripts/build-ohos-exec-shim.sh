#!/bin/bash
# Build the LD_PRELOAD exec interposer as a signed HAP native library.
# Usage: ARCH=aarch64 scripts/build-ohos-exec-shim.sh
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
LIB_DIR=${NATIVE_EXEC_LIBS:-$REPO/app/entry/libs/$ABI}
mkdir -p "$LIB_DIR"
"$N/llvm/bin/clang" --target="$TARGET" --sysroot="$N/sysroot" \
  -O2 -fPIC -shared -Wl,-soname,libohos_exec_preload.so \
  -o "$LIB_DIR/libohos_exec_preload.so" \
  "$REPO/app/native-exec/exec-shim/ohos_exec.c" \
  "$REPO/app/native-exec/exec-shim/preload.c"
"$N/llvm/bin/llvm-strip" "$LIB_DIR/libohos_exec_preload.so"
chmod 644 "$LIB_DIR/libohos_exec_preload.so"
echo "exec shim: $LIB_DIR/libohos_exec_preload.so"
