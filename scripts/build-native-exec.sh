#!/bin/bash
# Build the bundled ELF programs for the release-safe loader.
#
# The HarmonyOS application sandbox denies execve(2) for app-private files
# and (in release) denies anonymous executable memory.  The programs are
# therefore shipped as signed HAP native libraries, and runtime/libexec
# contains tiny stubs that name the library:
#
#   runtime/libexec/hello        (0755, text: OHOS-BUNDLE/1 / lib name)
#   app/entry/libs/<abi>/libohos_exec_hello.so   (signed HAP code)
#
# Emacs maps the library's PT_LOAD segments directly from the bundle file
# (executable pages are file-backed and signed) instead of copying them
# into anonymous memory.
#
# Usage: ARCH=aarch64 scripts/build-native-exec.sh
# Output:
#   app/entry/libs/<abi>/libohos_exec_*.so   (HAP native libraries)
#   build/native-exec/<arch>/<name>          (runtime/libexec stubs)
#   build/native-exec/<arch>.manifest.json   (name -> library, linkage)
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
. "$REPO/scripts/env.sh"
ARCH=${ARCH:-aarch64}
N=$CT/sdk/default/openharmony/native
STUB_OUT=${NATIVE_EXEC_OUT:-$BUILD_ROOT/native-exec/$ARCH}
MANIFEST=${NATIVE_EXEC_MANIFEST:-$BUILD_ROOT/native-exec/$ARCH.manifest.json}

case "$ARCH" in
  aarch64) TARGET=aarch64-linux-ohos; ABI=arm64-v8a ;;
  x86_64)  TARGET=x86_64-linux-ohos;  ABI=x86_64 ;;
  *) echo "unsupported ARCH: $ARCH" >&2; exit 2 ;;
esac
LIB_OUT=${NATIVE_EXEC_LIBS:-$REPO/app/entry/libs/$ABI}

[ -x "$N/llvm/bin/clang" ] || { echo "missing target clang under $N" >&2; exit 1; }

rm -rf "$STUB_OUT"
mkdir -p "$STUB_OUT" "$LIB_OUT"
rm -f "$LIB_OUT"/libohos_exec_*.so
ARCH="$ARCH" "$REPO/scripts/build-ohos-exec-shim.sh" >/dev/null
TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

: > "$TMP/manifest"

# Third-party busybox: one signed library plus one stub per applet.
BUSYBOX_STUB_DIR="$STUB_OUT" BUSYBOX_LIB_DIR="$LIB_OUT" \
  BUSYBOX_MANIFEST="$TMP/manifest.busybox" ARCH="$ARCH" \
  "$REPO/scripts/build-ohos-busybox.sh"

# P1 third-party single-process tool: SQLite shell.
if [ "${SKIP_THIRD_PARTY:-0}" != 1 ]; then
  THIRD_PARTY_STUB_DIR="$STUB_OUT" THIRD_PARTY_LIB_DIR="$LIB_OUT" \
    THIRD_PARTY_MANIFEST="$TMP/manifest.thirdparty" ARCH="$ARCH" \
    "$REPO/scripts/build-ohos-sqlite3-cli.sh"
# libcurl is linked statically into git-remote-http; build it on demand.
  if [ ! -f "$BUILD_ROOT/deps/$ABI/curl/lib/libcurl.a" ]; then
    ABI="$ABI" "$REPO/scripts/build-ohos-libcurl.sh" >/dev/null
  fi
# OpenSSH client (static OpenSSL) for Git's ssh transport.
  if [ ! -f "$LIB_OUT/libohos_exec_ssh.so" ]; then
    if [ ! -f "$BUILD_ROOT/deps/$ABI/openssl/lib/libcrypto.a" ]; then
      ABI="$ABI" "$REPO/scripts/build-ohos-openssl.sh" >/dev/null
    fi
    THIRD_PARTY_STUB_DIR="$STUB_OUT" THIRD_PARTY_LIB_DIR="$LIB_OUT" \
      THIRD_PARTY_MANIFEST="$TMP/manifest.ssh" ABI="$ABI" \
      "$REPO/scripts/build-ohos-openssh.sh" >/dev/null
  fi
  THIRD_PARTY_STUB_DIR="$STUB_OUT" THIRD_PARTY_LIB_DIR="$LIB_OUT" \
    THIRD_PARTY_MANIFEST="$TMP/manifest.git" ARCH="$ARCH" \
    "$REPO/scripts/build-ohos-git.sh"
else
  # SKIP_THIRD_PARTY=1 builds only the self-contained tools and busybox.
  # It is used to check the second ABI (x86_64) without rebuilding the
  # heavy third-party stacks for it.
  : > "$TMP/manifest.thirdparty"
  : > "$TMP/manifest.git"
fi
THIRD_PARTY_STUB_DIR="$STUB_OUT" THIRD_PARTY_LIB_DIR="$LIB_OUT" \
  THIRD_PARTY_MANIFEST="$TMP/manifest.make" ABI="$ABI" \
  "$REPO/scripts/build-ohos-make.sh" >/dev/null
THIRD_PARTY_STUB_DIR="$STUB_OUT" THIRD_PARTY_LIB_DIR="$LIB_OUT" \
  THIRD_PARTY_MANIFEST="$TMP/manifest.file" ABI="$ABI" \
  "$REPO/scripts/build-ohos-file.sh" >/dev/null
THIRD_PARTY_STUB_DIR="$STUB_OUT" THIRD_PARTY_LIB_DIR="$LIB_OUT" \
  THIRD_PARTY_MANIFEST="$TMP/manifest.zstd" ABI="$ABI" \
  "$REPO/scripts/build-ohos-zstd.sh" >/dev/null
THIRD_PARTY_STUB_DIR="$STUB_OUT" THIRD_PARTY_LIB_DIR="$LIB_OUT" \
  THIRD_PARTY_MANIFEST="$TMP/manifest.zip" ABI="$ABI" \
  "$REPO/scripts/build-ohos-zip.sh" >/dev/null
THIRD_PARTY_STUB_DIR="$STUB_OUT" THIRD_PARTY_LIB_DIR="$LIB_OUT" \
  THIRD_PARTY_MANIFEST="$TMP/manifest.emacs-tools" ABI="$ABI" \
  "$REPO/scripts/build-ohos-emacs-tools.sh" >/dev/null
# Manifest is kept outside the stub directory so runtime/libexec contains
# only the stubs.
: > "$TMP/manifest.ssh"
[ -f "$BUILD_ROOT/native-exec/$ABI.ssh.manifest.jsonl" ] && \
  cp -f "$BUILD_ROOT/native-exec/$ABI.ssh.manifest.jsonl" "$TMP/manifest.ssh"
cat "$TMP/manifest" "$TMP/manifest.busybox" "$TMP/manifest.thirdparty" \
  "$TMP/manifest.git" "$TMP/manifest.ssh" "$TMP/manifest.make" \
  "$TMP/manifest.file" "$TMP/manifest.zstd" "$TMP/manifest.zip" \
  "$TMP/manifest.emacs-tools" > "$TMP/manifest.all"
{
  echo '['
  sed 's/^/  /; $!s/$/,/' "$TMP/manifest.all"
  echo ']'
} > "$MANIFEST"

echo "native-exec libraries: $LIB_OUT"
echo "native-exec stubs:     $STUB_OUT"
for f in "$STUB_OUT"/hello "$STUB_OUT"/hello-static "$STUB_OUT"/hello-pie \
         "$STUB_OUT"/cpphello "$STUB_OUT"/cat "$STUB_OUT"/sleep \
         "$STUB_OUT"/err "$STUB_OUT"/exit "$STUB_OUT"/term \
         "$STUB_OUT"/spawn "$STUB_OUT"/busybox "$STUB_OUT"/sqlite3 \
         "$STUB_OUT"/git; do
  [ -e "$f" ] || continue
  printf '  %-14s -> %s (%s bytes)\n' "$(basename "$f")" \
    "$(sed -n '2p' "$f")" "$(stat -c %s "$f")"
done
echo "  ... $(( $(find "$STUB_OUT" -maxdepth 1 -type f | wc -l) - 10 )) further stubs"
echo "busybox applets: $(grep -c 'applet' "$TMP/manifest.busybox" || true)"
echo "third-party tools: $(cat "$TMP/manifest.thirdparty" "$TMP/manifest.git" "$TMP/manifest.ssh" | grep -c 'third_party' || true)"
