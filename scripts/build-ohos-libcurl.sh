#!/bin/bash
# Build a static libcurl for the OHOS target using the existing GnuTLS static
# dependency chain.  The result is linked into git-remote-http so the helper
# has no runtime libcurl/TLS dependency.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/scripts/env.sh"
TP=$ROOT/third_party
SDK=${OHOS_SDK:-$CT/sdk/default/openharmony}
LLVM=$SDK/native/llvm/bin
SYSROOT=$SDK/native/sysroot
ABI=${ABI:-arm64-v8a}
case $ABI in
  arm64-v8a) TRIPLE=aarch64-linux-ohos; CONFIGURE_HOST=aarch64-linux-gnu ;;
  x86_64)    TRIPLE=x86_64-linux-ohos;  CONFIGURE_HOST=x86_64-linux-gnu ;;
  *) echo "unsupported abi: $ABI" >&2; exit 2 ;;
esac
PREFIX=${DEPS_PREFIX:-$BUILD_ROOT/deps/$ABI}
CURL_PREFIX=${CURL_PREFIX:-$BUILD_ROOT/deps/$ABI/curl}
WORK=$TP/build
VER=$(python3 - "$TP/versions.json" <<'PY'
import json,sys
print(json.load(open(sys.argv[1]))['curl']['version'])
PY
)
SHA=$(python3 - "$TP/versions.json" <<'PY'
import json,sys
print(json.load(open(sys.argv[1]))['curl']['sha256'])
PY
)
ARCH=$TP/src/curl-$VER.tar.xz
[ -f "$ARCH" ] || { echo "missing $ARCH" >&2; exit 1; }
echo "$SHA  $ARCH" | sha256sum -c - >/dev/null
mkdir -p "$WORK" "$CURL_PREFIX"
if [ ! -d "$WORK/curl-$VER" ]; then
  tar -C "$WORK" -xf "$ARCH"
fi
cd "$WORK/curl-$VER"
export CC="$LLVM/clang --target=$TRIPLE --sysroot=$SYSROOT"
export AR="$LLVM/llvm-ar" NM="$LLVM/llvm-nm" RANLIB="$LLVM/llvm-ranlib"
export PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig"
export PKG_CONFIG_LIBDIR="$PREFIX/lib/pkgconfig"
export LDFLAGS="-L$PREFIX/lib -L$SYSROOT/usr/lib/$TRIPLE"
export LIBS="-Wl,--start-group -lgnutls -lnettle -lhogweed -lgmp -ltasn1 -lunistring -Wl,--end-group -lz -lm -lpthread"
./configure --host="$CONFIGURE_HOST" --prefix="$CURL_PREFIX" \
  --disable-shared --enable-static \
  --with-gnutls="$PREFIX" \
  --without-libpsl --without-libidn2 --without-brotli --without-zstd \
  --without-nghttp2 --disable-ldap --disable-ldaps \
  --disable-rtsp --disable-dict --disable-telnet --disable-tftp \
  --disable-pop3 --disable-imap --disable-smtp --disable-gopher \
  --disable-mqtt --disable-manual --disable-docs --disable-debug \
  >/dev/null
make -j"${JOBS:-$(nproc)}" >/dev/null
make install >/dev/null
echo "libcurl: $CURL_PREFIX/lib/libcurl.a"
"$CURL_PREFIX/bin/curl-config" --version
