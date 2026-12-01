#!/bin/bash
# Internal build step: assemble the runtime tree from this checkout.
#
# The runtime is lisp/ + leim/ + etc/ of the current Emacs source tree (the
# byte-compiled .elc files are generated there during the Emacs build).  No
# externally installed Emacs tree is needed.
#
# Usage: ARCH=aarch64 scripts/build-runtime-stage.sh [arch]
# Output: build/runtime/<arch> (override with RUNTIME_BUILD)
set -euo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
. "$REPO/scripts/env.sh"
ARCH=${1:-${ARCH:-aarch64}}
STAGE=${RUNTIME_BUILD:-$BUILD_ROOT/runtime/$ARCH}

for d in lisp leim etc; do
  [ -d "$REPO/emacs/$d" ] || { echo "missing emacs/$d" >&2; exit 1; }
done

rm -rf "$STAGE"
mkdir -p "$STAGE"
for d in lisp leim etc; do
  cp -a "$REPO/emacs/$d" "$STAGE/$d"
done
# Info manuals are built alongside Emacs; install them where Info looks.
if [ -d "$REPO/emacs/info" ]; then
  mkdir -p "$STAGE/share"
  cp -a "$REPO/emacs/info" "$STAGE/share/info"
fi

# Bundled ELF programs live next to lisp/ and are what `exec-path'
# resolves through EMACSPATH.  They are produced by
# scripts/build-native-exec.sh; a missing tree is not fatal so a plain
# Lisp rebuild still works, but the loader then has nothing to run.
NATIVE_EXEC=${NATIVE_EXEC_OUT:-$BUILD_ROOT/native-exec/$ARCH}
if [ -d "$NATIVE_EXEC" ]; then
  cp -a "$NATIVE_EXEC" "$STAGE/libexec"
  chmod 755 "$STAGE"/libexec/*
else
  echo "no native-exec tree at $NATIVE_EXEC; runtime has no libexec/" >&2
fi

# Git's init templates (hooks etc.); the term file points GIT_TEMPLATE_DIR
# here.  They live under etc/ so the existing packer/installer already ship
# them.
# file/libmagic database.
if [ -f "$BUILD_ROOT/file/magic.mgc" ]; then
  mkdir -p "$STAGE/etc/file"
  cp -f "$BUILD_ROOT/file/magic.mgc" "$STAGE/etc/file/magic.mgc"
fi

GIT_TEMPLATES=$BUILD_ROOT/native-exec/$ARCH.git-templates
if [ -d "$GIT_TEMPLATES" ]; then
  mkdir -p "$STAGE/etc/git-core"
  cp -a "$GIT_TEMPLATES" "$STAGE/etc/git-core/templates"
fi

if [ -f "$REPO/toolset/toolset.json" ]; then
  "$REPO/scripts/toolset/verify.sh" --write-runtime "$STAGE/toolset.json"
fi
echo "runtime stage: $STAGE"
