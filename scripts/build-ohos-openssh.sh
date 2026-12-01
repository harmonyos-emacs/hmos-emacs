#!/bin/bash
# Build only the OpenSSH client (ssh) for Git's SSH transport.  No sshd,
# PAM, Kerberos, SELinux or setuid server pieces.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/scripts/env.sh"
TP=$ROOT/third_party
SDK=${OHOS_SDK:-$CT/sdk/default/openharmony}
LLVM=$SDK/native/llvm/bin
SYSROOT=$SDK/native/sysroot
ABI=${ABI:-arm64-v8a}
case $ABI in
  arm64-v8a) TRIPLE=aarch64-linux-ohos; CONFIGURE_HOST=aarch64-linux-gnu; ABI_DIR=arm64-v8a ;;
  x86_64)    TRIPLE=x86_64-linux-ohos;  CONFIGURE_HOST=x86_64-linux-gnu; ABI_DIR=x86_64 ;;
  *) echo "unsupported abi: $ABI" >&2; exit 2 ;;
esac
OPENSSL_PREFIX=${OPENSSL_PREFIX:-$BUILD_ROOT/deps/$ABI/openssl}
STUB_DIR=${THIRD_PARTY_STUB_DIR:-$BUILD_ROOT/native-exec/$ABI_DIR}
LIB_DIR=${THIRD_PARTY_LIB_DIR:-$ROOT/app/entry/libs/$ABI_DIR}
MANIFEST=${THIRD_PARTY_MANIFEST:-$BUILD_ROOT/native-exec/$ABI_DIR.ssh.manifest.jsonl}
VER=$(python3 - "$TP/versions.json" <<'PY'
import json,sys
print(json.load(open(sys.argv[1]))['openssh']['version'])
PY
)
SHA=$(python3 - "$TP/versions.json" <<'PY'
import json,sys
print(json.load(open(sys.argv[1]))['openssh']['sha256'])
PY
)
ARCH=$TP/src/openssh-$VER.tar.gz
[ -f "$ARCH" ] || { echo "missing $ARCH" >&2; exit 1; }
echo "$SHA  $ARCH" | sha256sum -c - >/dev/null
WORK=$TP/build
mkdir -p "$WORK" "$STUB_DIR" "$LIB_DIR"
if [ ! -d "$WORK/openssh-$VER" ]; then
  tar -C "$WORK" -xzf "$ARCH"
fi
cd "$WORK/openssh-$VER"
if ! grep -q OHOS_UID_FALLBACK ssh.c; then
  python3 "$ROOT/scripts/patch-openssh-uid.py" ssh.c
fi
if ! grep -q OHOS_TILDE_FALLBACK misc.c; then
  python3 "$ROOT/scripts/patch-openssh-tilde.py" misc.c
fi
export CC="$LLVM/clang --target=$TRIPLE --sysroot=$SYSROOT"
export AR="$LLVM/llvm-ar" RANLIB="$LLVM/llvm-ranlib" NM="$LLVM/llvm-nm"
export CFLAGS="-I$OPENSSL_PREFIX/include -I$SYSROOT/usr/include -I$ROOT/app/native-exec/busybox-compat"
export LDFLAGS="-L$OPENSSL_PREFIX/lib -L$SYSROOT/usr/lib/$TRIPLE"
./configure --host="$CONFIGURE_HOST" \
  --with-ssl-dir="$OPENSSL_PREFIX" --with-zlib="$SYSROOT/usr" \
  --without-pam --without-selinux --without-kerberos5 --without-audit \
  --without-shadow --disable-etc-default-login \
  --with-privsep-path=/var/empty \
  --prefix=/usr >/dev/null
# config.status can end up newer than config.h, which makes make
# regenerate config.h while the compile is already running; the sources
# then see a half written config.h and fail on the missing sizes.
touch config.h
rm -f ssh
make -j"${JOBS:-$(nproc)}" ssh >/dev/null
"$LLVM/llvm-strip" ssh
cp -f ssh "$LIB_DIR/libohos_exec_ssh.so"
chmod 644 "$LIB_DIR/libohos_exec_ssh.so"
printf 'OHOS-BUNDLE/1\nlibohos_exec_ssh.so\n' > "$STUB_DIR/ssh"
chmod 755 "$STUB_DIR/ssh"
: > "$MANIFEST"
printf '{"name":"ssh","lib":"libohos_exec_ssh.so","linkage":"dynamic","third_party":true}\n' >> "$MANIFEST"
echo "ssh: $LIB_DIR/libohos_exec_ssh.so"
