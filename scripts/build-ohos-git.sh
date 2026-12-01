#!/bin/bash
# Build a local-VC-only git as a signed HAP native library.
#
# P2 of docs/tasks/runtime-subprocess-roadmap.md.  Remote helpers (curl,
# openssl, expat, gettext, perl, python, tcl/tk, pthreads) are disabled; the
# single git binary can still run the built-in local workflows (init, add,
# commit, log, diff, status).  Emacs' vc-git calls this binary directly;
# the shell cannot exec its stub.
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
VER=2.47.1
SHA=f3d8f9bb23ae392374e91cd9d395970dabc5b9c5ee72f39884613cd84a6ed310
ARCHIVE=$REPO/third_party/src/git-$VER.tar.xz
STUB_DIR=${THIRD_PARTY_STUB_DIR:-$BUILD_ROOT/native-exec/$ARCH}
LIB_DIR=${THIRD_PARTY_LIB_DIR:-$REPO/app/entry/libs/$ABI}
MANIFEST=${THIRD_PARTY_MANIFEST:-$BUILD_ROOT/native-exec/$ARCH.git.manifest.jsonl}
WORK=$BUILD_ROOT/git/$VER-$ARCH
SRC=$WORK/git-$VER
STAMP=$WORK/.stamp
LIB=$LIB_DIR/libohos_exec_git.so
mkdir -p "$WORK" "$STUB_DIR" "$LIB_DIR"
[ -f "$ARCHIVE" ] || { echo "missing $ARCHIVE" >&2; exit 1; }
if [ "$(sha256sum "$ARCHIVE" | awk '{print $1}')" != "$SHA" ]; then
  echo "git archive checksum mismatch: $ARCHIVE" >&2
  exit 1
fi

WANT=$(sha256sum "$ARCHIVE" | sha256sum | awk '{print $1}')
if [ "${GIT_REBUILD:-0}" = 1 ] || [ ! -f "$LIB" ] \
   || [ "$(cat "$STAMP" 2>/dev/null || true)" != "$WANT" ]; then
  rm -rf "$SRC"
  tar xJf "$ARCHIVE" -C "$WORK"
  echo "== build git $VER for $ARCH"
  CURL_PREFIX=${CURL_PREFIX:-$BUILD_ROOT/deps/$ABI/curl}
  CURL_CONFIG=$CURL_PREFIX/bin/curl-config
  CURL_STATIC=$("$CURL_CONFIG" --static-libs)
  ( cd "$SRC"
    make -j"${JOBS:-$(nproc)}" \
      CC="$N/llvm/bin/clang --target=$TARGET --sysroot=$N/sysroot" \
      AR="$N/llvm/bin/llvm-ar" RANLIB="$N/llvm/bin/llvm-ranlib" \
      STRIP="$N/llvm/bin/llvm-strip" \
      NO_GETTEXT=1 NO_PERL=1 NO_PYTHON=1 NO_TCLTK=1 \
      NO_OPENSSL=1 NO_EXPAT=1 NO_ICONV=1 NO_LIBPCRE2=1 \
      NO_REGEX=NeedsStartEnd NO_PTHREADS=1 \
      CURL_CONFIG="$CURL_CONFIG" CURL_LIBCURL="$CURL_STATIC" \
      CURL_CFLAGS="-I$CURL_PREFIX/include" \
      CFLAGS="-I$N/sysroot/usr/include -O2" \
      LDFLAGS="-L$N/sysroot/usr/lib/aarch64-linux-ohos" \
      git git-upload-pack git-receive-pack git-remote-http )
  for bin in git git-upload-pack git-receive-pack git-remote-http; do
    "$N/llvm/bin/llvm-strip" "$SRC/$bin"
  done
  cp -f "$SRC/git" "$LIB"
  cp -f "$SRC/git-upload-pack" "$LIB_DIR/libohos_exec_git_upload_pack.so"
  cp -f "$SRC/git-receive-pack" "$LIB_DIR/libohos_exec_git_receive_pack.so"
  cp -f "$SRC/git-remote-http" "$LIB_DIR/libohos_exec_git_remote_http.so"
  chmod 644 "$LIB" "$LIB_DIR/libohos_exec_git_upload_pack.so" \
    "$LIB_DIR/libohos_exec_git_receive_pack.so" \
    "$LIB_DIR/libohos_exec_git_remote_http.so"
  # The source templates use flattened "hooks--foo" names; the templates
  # Makefile expands them into hooks/foo and rewrites the sample shebangs.
  make -C "$SRC/templates" all >/dev/null
  rm -rf "$BUILD_ROOT/native-exec/$ARCH.git-templates"
  mkdir -p "$BUILD_ROOT/native-exec/$ARCH.git-templates"
  cp -a "$SRC/templates/blt/." "$BUILD_ROOT/native-exec/$ARCH.git-templates/"
  # Do not copy the sysroot libz.so: it is a linker stub, and putting it in
  # the HAP lib dir would shadow the real system zlib for libemacs_gui.so.
  echo "$WANT" > "$STAMP"
fi

if ! "$N/llvm/bin/llvm-readelf" -h "$LIB" | grep -q "AArch64"; then
  echo "git binary has the wrong architecture" >&2
  exit 1
fi
printf 'OHOS-BUNDLE/1\nlibohos_exec_git.so\n' > "$STUB_DIR/git"
printf 'OHOS-BUNDLE/1\nlibohos_exec_git_upload_pack.so\n' > "$STUB_DIR/git-upload-pack"
printf 'OHOS-BUNDLE/1\nlibohos_exec_git_receive_pack.so\n' > "$STUB_DIR/git-receive-pack"
printf 'OHOS-BUNDLE/1\nlibohos_exec_git_remote_http.so\n' > "$STUB_DIR/git-remote-http"
printf 'OHOS-BUNDLE/1\nlibohos_exec_git_remote_http.so\n' > "$STUB_DIR/git-remote-https"
chmod 755 "$STUB_DIR/git" "$STUB_DIR/git-upload-pack" "$STUB_DIR/git-receive-pack" \
  "$STUB_DIR/git-remote-http" "$STUB_DIR/git-remote-https"
: > "$MANIFEST"
printf '{"name":"git","lib":"libohos_exec_git.so","linkage":"dynamic","third_party":true}\n' >> "$MANIFEST"
printf '{"name":"git-upload-pack","lib":"libohos_exec_git_upload_pack.so","linkage":"dynamic","third_party":true}\n' >> "$MANIFEST"
printf '{"name":"git-receive-pack","lib":"libohos_exec_git_receive_pack.so","linkage":"dynamic","third_party":true}\n' >> "$MANIFEST"
printf '{"name":"git-remote-http","lib":"libohos_exec_git_remote_http.so","linkage":"dynamic","third_party":true}\n' >> "$MANIFEST"
printf '{"name":"git-remote-https","lib":"libohos_exec_git_remote_http.so","linkage":"dynamic","third_party":true}\n' >> "$MANIFEST"
echo "git: $LIB ($(stat -c %s "$LIB") bytes)"
