#!/bin/bash
# Verify the bundled ELF feature.
#
#   host    run the loader on the build host (Linux, host compiler)
#   qemu    run the aarch64 loader under qemu-user (OHOS toolchain)
#   device  install the HAP on a device, run the in-app selftest and
#           check the published report
#
# The three parts are independent: the host and qemu runs need no
# device, the device run needs a signed HAP (dist/*.hap) and a target.
#
# Usage:
#   scripts/verify-bundled-elf.sh [--host] [--qemu] [--device]
#                                  [--hap FILE] [--timeout SECONDS]
#
# With no argument every part that can run in the current environment is
# run.
set -uo pipefail

REPO=$(cd "$(dirname "$0")/.." && pwd)
. "$REPO/scripts/env.sh"
HAP=${HAP:-}
TIMEOUT=${TIMEOUT:-600}
DO_HOST=0
DO_QEMU=0
DO_DEVICE=0

while [ $# -gt 0 ]; do
  case "$1" in
    --host) DO_HOST=1 ;;
    --qemu) DO_QEMU=1 ;;
    --device) DO_DEVICE=1 ;;
    --hap) shift; HAP=${1:-} ;;
    --timeout) shift; TIMEOUT=${1:-600} ;;
    *) echo "unknown option: $1" >&2; exit 2 ;;
  esac
  shift
done
if [ "$DO_HOST$DO_QEMU$DO_DEVICE" = "000" ]; then
  DO_HOST=1
  DO_QEMU=1
  DO_DEVICE=1
fi

rc=0
note() { printf '\n== %s\n' "$*"; }
fail() { printf 'FAIL: %s\n' "$*"; rc=1; }

# ---------------------------------------------------------------- host
if [ "$DO_HOST" = 1 ]; then
  note "host loader test (Linux, host compiler)"
  if ! "$REPO/scripts/host-loader-test/run-host-test.sh"; then
    fail "host loader test"
  fi
fi

# ---------------------------------------------------------------- qemu
if [ "$DO_QEMU" = 1 ]; then
  note "aarch64 loader test (qemu-user, OHOS toolchain)"
  if ! "$REPO/scripts/host-loader-test/run-qemu-aarch64-test.sh"; then
    fail "aarch64 loader test"
  fi
fi

# -------------------------------------------------------------- device
if [ "$DO_DEVICE" = 1 ]; then
  note "device acceptance test"
  if [ -z "$HAP" ]; then
    # The newest HAP of the device ABI; the x86_64 build is a different
    # architecture and cannot be installed on an aarch64 device.
    HAP=$(ls -1t "$REPO"/dist/*.hap 2>/dev/null | grep -v x86_64 | head -1)
  fi
  if [ -z "$HAP" ] || [ ! -f "$HAP" ]; then
    fail "no HAP to install (build one with scripts/build-release-app.sh)"
  elif [ -z "$TARGET" ]; then
    fail "no device target (set TARGET in .env.local)"
  else
    echo "hap:    $HAP"
    echo "target: $TARGET"
    "$HDC" -t "$TARGET" shell "aa force-stop emacs.hmos.org" >/dev/null 2>&1
    # The provisioning type changes between the debug and the release
    # profile, so an installed package of the other type has to go
    # first; the uninstall also drops the old runtime stage.
    "$HDC" -t "$TARGET" uninstall emacs.hmos.org >/dev/null 2>&1
    if ! "$HDC" -t "$TARGET" install "$HAP" 2>&1 | tail -2; then
      fail "install $HAP"
    else
      "$HDC" -t "$TARGET" shell \
        "aa start -b emacs.hmos.org -a EntryAbility --ps demo selftest" \
        >/dev/null 2>&1
      # The report is published to hilog by the ArkTS page.  The hilog
      # buffer rotates, so the summary is selected by the process id of
      # this run instead of by position in the buffer.
      pid=""
      deadline=$(( $(date +%s) + TIMEOUT ))
      summary=""
      while [ "$(date +%s)" -lt "$deadline" ]; do
        sleep 5
        pid=$("$HDC" -t "$TARGET" shell "pidof emacs.hmos.org" 2>/dev/null \
          | tr -d '\r' | head -1)
        [ -n "$pid" ] || continue
        summary=$("$HDC" -t "$TARGET" shell "hilog -x -T selftest" 2>/dev/null \
          | grep -a " $pid " | grep -a 'SUMMARY pass=' | tail -1)
        [ -n "$summary" ] && break
      done
      if [ -z "$summary" ]; then
        fail "no selftest summary in hilog within ${TIMEOUT}s"
      else
        echo "$summary"
        pass=$(printf '%s' "$summary" | sed -n 's/.*SUMMARY pass=\([0-9]*\).*/\1/p')
        failed=$(printf '%s' "$summary" | sed -n 's/.*fail=\([0-9]*\).*/\1/p')
        if [ "${failed:-1}" != "0" ]; then
          fail "device selftest fail=$failed"
          "$HDC" -t "$TARGET" shell "hilog -x -T selftest" 2>/dev/null \
            | grep -a ' FAILED \|expected=' | tail -30
        else
          # Print the per-check results too; the summary alone is not
          # enough to diagnose a device-only failure.
          "$HDC" -t "$TARGET" shell "hilog -x -T selftest" 2>/dev/null \
            | grep -a " $pid " | grep -a 'PASS \|FAIL \|SUMMARY ' \
            | sed 's/^.*selftest: //' | tail -80
          echo "device selftest: pass=$pass fail=0"
        fi
      fi
    fi
  fi
fi

note "result"
if [ "$rc" = 0 ]; then
  echo "verify-bundled-elf: OK"
else
  echo "verify-bundled-elf: FAILED"
fi
exit $rc
