#!/bin/bash
# file/libmagic for Dired and mime-type detection.
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd)
. "$ROOT/scripts/env.sh"
TP=$ROOT/third_party
N=$CT/sdk/default/openharmony/native
ABI=${ABI:-arm64-v8a}
case "$ABI" in
  arm64-v8a) TRIPLE=aarch64-linux-ohos; HOST=aarch64-linux-gnu; ABI_DIR=arm64-v8a ;;
  x86_64) TRIPLE=x86_64-linux-ohos; HOST=x86_64-linux-gnu; ABI_DIR=x86_64 ;;
  *) exit 2 ;;
esac
VER=$(python3 - "$TP/versions.json" <<'PY'
import json,sys; print(json.load(open(sys.argv[1]))['file']['version'])
PY
)
SHA=$(python3 - "$TP/versions.json" <<'PY'
import json,sys; print(json.load(open(sys.argv[1]))['file']['sha256'])
PY
)
ARCH=$TP/src/file-$VER.tar.gz
[ -f "$ARCH" ] || { echo "missing $ARCH" >&2; exit 1; }
echo "$SHA  $ARCH" | sha256sum -c - >/dev/null
WORK=$TP/build
SRC=$WORK/file-$VER
[ -d "$SRC" ] || tar -C "$WORK" -xzf "$ARCH"
cd "$SRC"
export CC="$N/llvm/bin/clang --target=$TRIPLE --sysroot=$N/sysroot"
export AR="$N/llvm/bin/llvm-ar" RANLIB="$N/llvm/bin/llvm-ranlib" NM="$N/llvm/bin/llvm-nm"
CFLAGS="-O2 -fPIE" ./configure --host="$HOST" --build=x86_64-pc-linux-gnu \
  --prefix=/usr --disable-shared --enable-static --disable-zlib \
  --disable-bzlib --disable-xzlib --disable-libseccomp >/dev/null
make -j"${JOBS:-$(nproc)}" >/dev/null
rm -rf stage
make install DESTDIR="$SRC/stage" >/dev/null
BIN=$SRC/stage/usr/bin/file
"$N/llvm/bin/llvm-strip" "$BIN"
LIB_DIR=${THIRD_PARTY_LIB_DIR:-$ROOT/app/entry/libs/$ABI_DIR}
STUB_DIR=${THIRD_PARTY_STUB_DIR:-$BUILD_ROOT/native-exec/$ABI_DIR}
MANIFEST=${THIRD_PARTY_MANIFEST:-$BUILD_ROOT/native-exec/$ABI_DIR.file.manifest.jsonl}
mkdir -p "$LIB_DIR" "$STUB_DIR" "$BUILD_ROOT/file"
cp -f "$BIN" "$LIB_DIR/libohos_exec_file.so"
chmod 644 "$LIB_DIR/libohos_exec_file.so"
printf 'OHOS-BUNDLE/1\nlibohos_exec_file.so\n' > "$STUB_DIR/file"
chmod 755 "$STUB_DIR/file"
cp -f "$SRC/stage/usr/share/misc/magic.mgc" "$BUILD_ROOT/file/magic.mgc"
: > "$MANIFEST"
printf '{"name":"file","lib":"libohos_exec_file.so","linkage":"dynamic","third_party":true}\n' >> "$MANIFEST"
echo "file: $LIB_DIR/libohos_exec_file.so"
