#!/bin/bash
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd); . "$ROOT/scripts/env.sh"
TP=$ROOT/third_party; N=$CT/sdk/default/openharmony/native; ABI=${ABI:-arm64-v8a}
case "$ABI" in arm64-v8a) TRIPLE=aarch64-linux-ohos; ABI_DIR=arm64-v8a;; x86_64) TRIPLE=x86_64-linux-ohos; ABI_DIR=x86_64;; *) exit 2;; esac
VER=$(python3 - "$TP/versions.json" <<'PY'
import json,sys; print(json.load(open(sys.argv[1]))['zip']['version'])
PY
)
SHA=$(python3 - "$TP/versions.json" <<'PY'
import json,sys; print(json.load(open(sys.argv[1]))['zip']['sha256'])
PY
)
A=$TP/src/zip30.tar.gz; [ -f "$A" ] || { echo missing $A >&2; exit 1; }
echo "$SHA  $A" | sha256sum -c - >/dev/null
S=$TP/build/zip30; [ -d "$S" ] || tar -C "$TP/build" -xzf "$A"
make -C "$S" -f unix/Makefile generic CC="$N/llvm/bin/clang --target=$TRIPLE --sysroot=$N/sysroot -O2 -fPIE" >/dev/null
LIB=${THIRD_PARTY_LIB_DIR:-$ROOT/app/entry/libs/$ABI_DIR}; STUB=${THIRD_PARTY_STUB_DIR:-$BUILD_ROOT/native-exec/$ABI_DIR}; MAN=${THIRD_PARTY_MANIFEST:-$BUILD_ROOT/native-exec/$ABI_DIR.zip.manifest.jsonl}
mkdir -p "$LIB" "$STUB"; cp -f "$S/zip" "$LIB/libohos_exec_zip.so"; "$N/llvm/bin/llvm-strip" "$LIB/libohos_exec_zip.so"; chmod 644 "$LIB/libohos_exec_zip.so"
printf 'OHOS-BUNDLE/1\nlibohos_exec_zip.so\n' > "$STUB/zip"; chmod 755 "$STUB/zip"
: > "$MAN"; printf '{"name":"zip","lib":"libohos_exec_zip.so","linkage":"dynamic","third_party":true}\n' >> "$MAN"
echo "zip: $LIB/libohos_exec_zip.so"
