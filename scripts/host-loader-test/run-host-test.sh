#!/bin/bash
# Run the bundled ELF loader on the build host.
#
# The device acceptance test (docs/tasks/bundled-elf.md) needs an
# HarmonyOS device.  The loader itself is ordinary C, so the same code
# path can be exercised on any Linux host: the stub file is a text file,
# execve(2) rejects it with ENOEXEC exactly like the app sandbox
# rejects it with EACCES, and the loader maps the program from a file
# and jumps to its entry.
#
# This script builds emacs/src/ohosproc.c with the host compiler, builds
# the test programs in every ELF form the loader supports, and runs the
# case matrix in scripts/host-loader-test/loader-host-test.c.
#
# Usage: scripts/host-loader-test/run-host-test.sh [--keep]
set -euo pipefail

REPO=$(cd "$(dirname "$0")/../.." && pwd)
HERE=$REPO/scripts/host-loader-test
CC=${CC:-cc}
KEEP=0
[ "${1:-}" = "--keep" ] && KEEP=1

WORK=$REPO/build/host-loader-test
BUNDLE=$WORK/bundle
rm -rf "$WORK"
mkdir -p "$WORK" "$BUNDLE"

# The loader includes <config.h>; provide the few macros it needs.
cat > "$WORK/config.h" <<'EOF'
#define _GNU_SOURCE 1
#define HAVE_SYS_AUXV_H 1
#define HAVE_SYS_SYSCALL_H 1
EOF

echo "== build loader and test driver with $CC"
"$CC" -O1 -g -Wall -Wextra -I "$WORK" -I "$REPO/emacs/src" \
  -o "$WORK/loader-host-test" \
  "$HERE/loader-host-test.c" "$REPO/emacs/src/ohosproc.c"

echo "== build test programs"
TOOLS=$REPO/tests/native-exec/tools
"$CC" -O1 -g -o "$BUNDLE/libohos_exec_hello.so" "$TOOLS/hello.c"
"$CC" -O1 -g -static -o "$BUNDLE/libohos_exec_hello_static.so" "$TOOLS/hello.c"
"$CC" -O1 -g -static-pie -o "$BUNDLE/libohos_exec_hello_pie.so" "$TOOLS/hello.c"
"$CC" -O1 -g -no-pie -o "$BUNDLE/libohos_exec_hello_nopie.so" "$TOOLS/hello.c"
"$CC" -O1 -g -o "$BUNDLE/libohos_exec_exit.so" "$TOOLS/exit.c"
"$CC" -O1 -g -o "$BUNDLE/libohos_exec_interp.so" "$HERE/interp.c"
# The exec interposer the loader injects with LD_PRELOAD; on the host it
# only has to be a valid shared object.
"$CC" -O1 -g -shared -fPIC -o "$BUNDLE/libohos_exec_preload.so" \
  -xc - <<'EOF'
int ohos_exec_preload_placeholder (void);
int
ohos_exec_preload_placeholder (void)
{
  return 0;
}
EOF

# A file that is not an ELF at all.
printf 'this is not an ELF file\n' > "$BUNDLE/notanelf.so"

# An ELF with a writable and executable segment: the loader must refuse
# it, because it cannot be mapped without RWX pages.
cp -f "$BUNDLE/libohos_exec_hello.so" "$BUNDLE/libohos_exec_rwx.so"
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
        if p_type == 1 and (p_flags & 0x2):        # PT_LOAD with PF_W
            struct.pack_into('<I', data, off + 4, p_flags | 0x1)  # PF_X
            patched += 1
    assert patched, 'no writable PT_LOAD segment found'
    f.seek(0)
    f.write(data)
print('patched RWX segment: %s' % path)
EOF

echo "== run case matrix"
set +e
"$WORK/loader-host-test" "$BUNDLE"
rc=$?
set -e

if [ "$KEEP" = 1 ]; then
  echo "kept $WORK"
else
  rm -rf "$WORK"
fi
exit $rc
