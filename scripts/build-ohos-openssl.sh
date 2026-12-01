#!/bin/bash
# Build static OpenSSL for the ssh client (the HTTPS helper uses GnuTLS).
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/scripts/env.sh"
TP=$ROOT/third_party
SDK=${OHOS_SDK:-$CT/sdk/default/openharmony}
LLVM=$SDK/native/llvm/bin
SYSROOT=$SDK/native/sysroot
ABI=${ABI:-arm64-v8a}
case $ABI in
  arm64-v8a) TRIPLE=aarch64-linux-ohos; OSSL_TARGET=linux-aarch64 ;;
  x86_64)    TRIPLE=x86_64-linux-ohos;  OSSL_TARGET=linux-x86_64 ;;
  *) echo "unsupported abi: $ABI" >&2; exit 2 ;;
esac
PREFIX=${OPENSSL_PREFIX:-$BUILD_ROOT/deps/$ABI/openssl}
VER=$(python3 - "$TP/versions.json" <<'PY'
import json,sys
print(json.load(open(sys.argv[1]))['openssl']['version'])
PY
)
SHA=$(python3 - "$TP/versions.json" <<'PY'
import json,sys
print(json.load(open(sys.argv[1]))['openssl']['sha256'])
PY
)
ARCH=$TP/src/openssl-$VER.tar.gz
[ -f "$ARCH" ] || { echo "missing $ARCH" >&2; exit 1; }
echo "$SHA  $ARCH" | sha256sum -c - >/dev/null
WORK=$TP/build
mkdir -p "$WORK" "$PREFIX"
if [ ! -d "$WORK/openssl-$VER" ]; then
  tar -C "$WORK" -xzf "$ARCH"
fi
cd "$WORK/openssl-$VER"
export CC="$LLVM/clang --target=$TRIPLE --sysroot=$SYSROOT"
export AR="$LLVM/llvm-ar" RANLIB="$LLVM/llvm-ranlib" NM="$LLVM/llvm-nm"
rm -rf "$PREFIX"
mkdir -p "$PREFIX"
make clean >/dev/null 2>&1 || true
./Configure "$OSSL_TARGET" no-shared no-tests no-asm \
  --prefix=/usr --openssldir=/etc/ssl \
  -D__OHOS__ >/dev/null
make -j"${JOBS:-$(nproc)}" >/dev/null
make install_sw DESTDIR="$PREFIX" >/dev/null
ln -sfn usr/lib "$PREFIX/lib"
ln -sfn usr/include "$PREFIX/include"
echo "openssl: $PREFIX/lib/libcrypto.a"
