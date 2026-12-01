#!/bin/bash
# Run the bundled ELF loader for aarch64 on an x86_64 host.
#
# The device acceptance test needs HarmonyOS hardware, and the host test
# (run-host-test.sh) runs the loader for the host architecture.  This
# script covers the remaining architecture of the product: it builds the
# loader and the test programs as aarch64 binaries with the OHOS
# toolchain (clang + the OHOS musl sysroot) and runs them under
# qemu-user, so the aarch64 code path - including the entry trampoline
# that the host build does not exercise - is verified on every build.
#
# Only static programs are used: a dynamically linked aarch64 binary
# would need the OHOS dynamic linker, which does not exist on the host.
#
# Usage: scripts/host-loader-test/run-qemu-aarch64-test.sh
set -euo pipefail

REPO=$(cd "$(dirname "$0")/../.." && pwd)
HERE=$REPO/scripts/host-loader-test
. "$REPO/scripts/env.sh"
N=$CT/sdk/default/openharmony/native
TARGET=aarch64-linux-ohos
CC="$N/llvm/bin/clang"

# qemu-user: use the one on PATH, else the copy unpacked under build/.
QEMU=$(command -v qemu-aarch64-static || true)
if [ -z "$QEMU" ] && [ -x "$REPO/build/qemu/usr/bin/qemu-aarch64-static" ]; then
  QEMU=$REPO/build/qemu/usr/bin/qemu-aarch64-static
fi
if [ -z "$QEMU" ]; then
  echo "qemu-aarch64-static not found; install qemu-user-static or" >&2
  echo "unpack it under build/qemu (apt-get download qemu-user-static)" >&2
  exit 2
fi

WORK=$REPO/build/host-loader-test-aarch64
BUNDLE=$WORK/bundle
rm -rf "$WORK"
mkdir -p "$WORK" "$BUNDLE"

cat > "$WORK/config.h" <<'EOF'
#define _GNU_SOURCE 1
#define HAVE_SYS_AUXV_H 1
#define HAVE_SYS_SYSCALL_H 1
EOF

echo "== build aarch64 loader and test driver ($TARGET)"
# The loader is linked high, like libemacs_gui.so is on the device, so
# that the static test programs keep their default link address: the
# loader refuses to map an image that would overlap its own code.
"$CC" --target="$TARGET" --sysroot="$N/sysroot" -O1 -g -static \
  -Wl,--image-base=0x20000000 \
  -Wall -Wextra -I "$WORK" -I "$REPO/emacs/src" \
  -o "$WORK/loader-host-test" \
  "$HERE/loader-host-test.c" "$REPO/emacs/src/ohosproc.c"

echo "== build aarch64 test programs"
TOOLS=$REPO/tests/native-exec/tools
"$CC" --target="$TARGET" --sysroot="$N/sysroot" -O1 -g -static \
  -o "$BUNDLE/libohos_exec_hello_static.so" "$TOOLS/hello.c"
"$CC" --target="$TARGET" --sysroot="$N/sysroot" -O1 -g -static-pie \
  -o "$BUNDLE/libohos_exec_hello_pie.so" "$TOOLS/hello.c"
"$CC" --target="$TARGET" --sysroot="$N/sysroot" -O1 -g -static \
  -o "$BUNDLE/libohos_exec_exit.so" "$TOOLS/exit.c"
"$CC" --target="$TARGET" --sysroot="$N/sysroot" -O1 -g -static \
  -o "$BUNDLE/libohos_exec_interp.so" "$HERE/interp.c"
printf 'this is not an ELF file\n' > "$BUNDLE/notanelf.so"

# An ELF with a writable and executable segment.
cp -f "$BUNDLE/libohos_exec_hello_static.so" "$BUNDLE/libohos_exec_rwx.so"
python3 - "$BUNDLE/libohos_exec_rwx.so" <<'EOF'
import struct, sys
path = sys.argv[1]
with open(path, 'r+b') as f:
    data = bytearray(f.read())
    assert data[:4] == b'\x7fELF', 'not an ELF'
    e_phoff = struct.unpack_from('<Q', data, 0x20)[0]
    e_phentsize = struct.unpack_from('<H', data, 0x36)[0]
    e_phnum = struct.unpack_from('<H', data, 0x38)[0]
    patched = 0
    for i in range(e_phnum):
        off = e_phoff + i * e_phentsize
        p_type, p_flags = struct.unpack_from('<II', data, off)
        if p_type == 1 and (p_flags & 0x2):
            struct.pack_into('<I', data, off + 4, p_flags | 0x1)
            patched += 1
    assert patched, 'no writable PT_LOAD segment found'
    f.seek(0)
    f.write(data)
print('patched RWX segment: %s' % path)
EOF

echo "== run case matrix under $QEMU"
set +e
"$QEMU" "$WORK/loader-host-test" --static-only "$BUNDLE"
rc=$?
set -e
rm -rf "$WORK"
exit $rc
