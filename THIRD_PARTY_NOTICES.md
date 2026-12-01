# Third-party notices

The HAP statically links the components below, except BusyBox, which is a separate static executable.  Version and archive hashes are
recorded in [`third_party/versions.json`](third_party/versions.json); the
corresponding sources and their own license files are in `third_party/src/`.

| Component | Version | License | Source |
| --- | --- | --- | --- |
| GNU Emacs | 31.1 + OHOS port | GPL-3.0-or-later | https://github.com/harmonyos-emacs/emacs |
| GnuTLS | 3.8.9 | LGPL-2.1-or-later OR GPL-3.0-or-later | https://www.gnutls.org/ |
| libcurl | 8.11.1 | MIT | https://curl.se/ |
| OpenSSL | 3.0.16 | Apache-2.0 | https://www.openssl.org/ |
| OpenSSH | 9.9p1 | BSD | https://www.openssh.com/ |
| Node.js | 24.9.0 | MIT | https://nodejs.org/ |
| GMP | 6.3.0 | LGPL-3.0-or-later OR GPL-2.0-or-later | https://gmplib.org/ |
| Nettle | 3.9.1 | LGPL-3.0-or-later OR GPL-2.0-or-later | https://www.lysator.liu.se/~nisse/nettle/ |
| libtasn1 | 4.19.0 | LGPL-2.1-or-later | https://www.gnu.org/software/libtasn1/ |
| libunistring | 1.2 | LGPL-3.0-or-later OR GPL-3.0-or-later | https://www.gnu.org/software/libunistring/ |
| ncurses | 6.5 | MIT/X11-style | https://invisible-island.net/ncurses/ |
| libxml2 | 2.12.10 | MIT | https://gitlab.gnome.org/GNOME/libxml2 |
| SQLite | 3.54.1 | Public Domain | https://www.sqlite.org/ |
| libpng | 1.6.44 | libpng/zlib-style | http://www.libpng.org/ |
| nanosvg | vendored | zlib-style | https://github.com/memononen/nanosvg |
| BusyBox | 1.37.0 | GPL-2.0-only | https://busybox.net/ (source: `third_party/src/busybox-1.37.0.tar.bz2`) |
| Git | 2.47.1 | GPL-2.0-only | https://git-scm.com/ (source: `third_party/src/git-2.47.1.tar.xz`) |
| zlib | OHOS sysroot | zlib-style | https://zlib.net/ |
| libc++_shared.so | OHOS SDK | Apache-2.0 WITH LLVM-exception | OHOS native SDK |

BusyBox is **not linked** into Emacs or the loader: it is a separate static
executable shipped as `libohos_exec_busybox.so` and started as a child process,
with one stub per applet.  Its complete corresponding source is the pinned
archive in `third_party/src/busybox-1.37.0.tar.bz2`; the exact configuration and
build script are `app/native-exec/busybox-ohos.config` and
`scripts/build-ohos-busybox.sh`; a local patch in
`third_party/busybox/patches/` marks the multi-call applet NOEXEC so ash can
dispatch applets without exec.  The build disables `FEATURE_SUID` because the
app sandbox blocks `setuid`/`setgid`; no additional restrictions are placed on
the GPLv2 code.  The GPLv2 text is in the archive (`LICENSE`).

Git is also a separate executable, shipped as `libohos_exec_git.so` with a
`git` stub and started directly by Emacs (`vc-git`).  Only local workflows are
built; remote helpers, curl, OpenSSL, expat, gettext, threads and Perl/Python
are disabled.  Its complete source is the pinned archive
`third_party/src/git-2.47.1.tar.xz`; the build script is
`scripts/build-ohos-git.sh`.

The Homacs application icon is original project artwork (source:
`docs/assets/homacs-icon.svg`) and is not a third-party component.

## Compatibility

All linked components are compatible with distributing the combined work under
GPL-3.0-or-later.  BusyBox is GPL-2.0-only and remains a separate program in the
same aggregate; it is not combined with the GPLv3 code.  LGPL components are used under their "or later" option; the
complete corresponding source and build scripts are provided so the LGPL
relinking/source obligations can be satisfied.  The full GPLv3 text is in
[`LICENSE`](LICENSE) and in the runtime at `etc/COPYING`.

The Emacs distribution also includes its own `COPYING`, `etc/COPYING`,
`lisp/COPYING` and `leim/COPYING` files, which are part of the runtime archive.

## SDK runtime libraries

The HAP also packages `libc++_shared.so` from the OHOS native SDK.  It is
distributed under the SDK's LLVM/libc++ license; the SDK terms and the
AppGallery developer agreement still apply.
