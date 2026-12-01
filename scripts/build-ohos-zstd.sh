#!/bin/bash
set -euo pipefail
ROOT=$(cd "$(dirname "$0")/.." && pwd); . "$ROOT/scripts/env.sh"
TP=$ROOT/third_party; N=$CT/sdk/default/openharmony/native; ABI=${ABI:-arm64-v8a}
case "$ABI" in arm64-v8a) TRIPLE=aarch64-linux-ohos; ABI_DIR=arm64-v8a;; x86_64) TRIPLE=x86_64-linux-ohos; ABI_DIR=x86_64;; *) exit 2;; esac
VER=$(python3 - "$TP/versions.json" <<'PY'
import json,sys; print(json.load(open(sys.argv[1]))['zstd']['version'])
PY
)
SHA=$(python3 - "$TP/versions.json" <<'PY'
import json,sys; print(json.load(open(sys.argv[1]))['zstd']['sha256'])
PY
)
A=$TP/src/zstd-$VER.tar.gz; [ -f "$A" ] || { echo missing $A >&2; exit 1; }
echo "$SHA  $A" | sha256sum -c - >/dev/null
S=$TP/build/zstd-$VER; [ -d "$S" ] || tar -C "$TP/build" -xzf "$A"
C="$N/llvm/bin/clang --target=$TRIPLE --sysroot=$N/sysroot -O2 -g0 -DNDEBUG -fPIE"
make -C "$S/lib" -j"${JOBS:-$(nproc)}" CC="$N/llvm/bin/clang" CFLAGS="${C#* }" libzstd.a >/dev/null
make -C "$S/programs" -j"${JOBS:-$(nproc)}" zstd CC="$N/llvm/bin/clang" CFLAGS="${C#* }" LDFLAGS=-static >/dev/null
LIB=${THIRD_PARTY_LIB_DIR:-$ROOT/app/entry/libs/$ABI_DIR}; STUB=${THIRD_PARTY_STUB_DIR:-$BUILD_ROOT/native-exec/$ABI_DIR}; MAN=${THIRD_PARTY_MANIFEST:-$BUILD_ROOT/native-exec/$ABI_DIR.zstd.manifest.jsonl}
mkdir -p "$LIB" "$STUB"; cp -f "$S/programs/zstd" "$LIB/libohos_exec_zstd.so"; "$N/llvm/bin/llvm-strip" "$LIB/libohos_exec_zstd.so"; chmod 644 "$LIB/libohos_exec_zstd.so"
printf 'OHOS-BUNDLE/1\nlibohos_exec_zstd.so\n' > "$STUB/zstd"; chmod 755 "$STUB/zstd"
: > "$MAN"; printf '{"name":"zstd","lib":"libohos_exec_zstd.so","linkage":"static","third_party":true}\n' >> "$MAN"
echo "zstd: $LIB/libohos_exec_zstd.so"
