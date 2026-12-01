<p align="center">
  <img src="docs/assets/homacs-icon.png" width="112" alt="Homacs icon">
</p>

<h1 align="center">Homacs</h1>

<p align="center">
  Native GNU Emacs for HarmonyOS NEXT — real Emacs, running in the app process.
</p>

Homacs runs GNU Emacs as `libemacs_gui.so` inside a HarmonyOS application.
ArkUI provides the window and surface; Emacs owns the Lisp runtime, redisplay
and a native renderer.  It is not a terminal emulator, a WebView wrapper, or a
remote editor.

## Highlights

- **Real Emacs 31.1** with the OHOS window-system backend.
- **Native GUI**: one OHOS surface, CJK text, IME, mouse/touch, menus,
  clipboard, drag-and-drop, PNG/SVG.
- **Bundled working tools**: shell, grep/sed/awk, git, ssh, sqlite3, make,
  file, zip, zstd, etags/ebrowse.
- **Controlled external commands**: tools ship as signed HAP libraries;
  `runtime/libexec` contains only small stubs.
- **Info manuals** shipped with the runtime.
- **Device-tested**: release profile4 selftest **30/30**.

## Status

| | |
| --- | --- |
| Platform | HarmonyOS NEXT / OpenHarmony |
| ABI | `arm64-v8a` |
| Emacs | 31.1 + OHOS port |
| Release | `1.0.5`, profile4 |
| Toolset | 11 tools, 376 stubs, 0 verify errors |

## What works

- Native GUI frames, text redisplay and CJK fonts.
- System IME, touch/mouse input, menus, clipboard, notifications and file drop.
- `shell`, `term`, Dired, `compile` (with bundled make), VC with bundled git.
- Local and remote Git: HTTPS and SSH transports.
- SQLite, file-type detection, zip/zstd archives, etags/ebrowse.
- Bundled BusyBox 1.37.0 with ash and 366 applets.

## Toolset

| Tool | Version | Use |
| --- | --- | --- |
| BusyBox + ash | 1.37.0 | shell, grep, sed, awk, find, tar, xz, less, wget |
| Git | 2.47.1 | local VC and remote helpers |
| OpenSSH / libcurl | 9.9p1 / 8.11.1 | Git SSH and HTTPS |
| SQLite | 3.54.1 | Org/roam and data files |
| GNU make | 4.4.1 | `compile` |
| file | 5.45 | file detection |
| zip / zstd | 3.0 / 1.5.6 | archives |
| etags / ebrowse | Emacs 31.1 | code navigation |

Tools are build-time signed HAP libraries, not a runtime package manager.
Adding another tool is a build/release decision; see
[`docs/bundled-elf-architecture.md`](docs/bundled-elf-architecture.md).

## Architecture

```text
ArkUI / XComponent
        │
   libentry.so
        │
   libemacs_gui.so ── Lisp runtime
        │               redisplay
        │               renderer
        │
   exec shim ── runtime/libexec/<cmd> stub
                     │
              signed HAP library in libs/arm64-v8a/
```

`runtime/libexec` is an executable namespace, not a root filesystem.  App-data
ELF files are not executable in release; bundled tools are loaded from the
signed HAP libraries.

## Build

Prerequisites and signing material live in `.env.local`; see
[`docs/build-deploy.md`](docs/build-deploy.md).

```bash
scripts/preflight.sh --build-only

# native runtime libraries + stubs
ARCH=aarch64 scripts/build-native-exec.sh

# clean Emacs + app build
ARCH=aarch64 scripts/clean-build.sh

# debug HAP and install
ARCH=aarch64 scripts/build-debug-app.sh
TARGET=<hdc-target> ARCH=aarch64 scripts/deploy.sh

# signed release HAP
ARCH=aarch64 scripts/build-release-app.sh
```

## Verify

```bash
# toolset manifest, stubs, dependencies and size
scripts/toolset/verify.sh

# loader on the host and under qemu-user
scripts/verify-bundled-elf.sh --host --qemu

# install the newest HAP and run the on-device suite
scripts/verify-bundled-elf.sh --device
```

The device command prints per-check PASS lines and the final `SUMMARY`.

## Repository layout

```text
app/          HAP shell, ArkUI pages and native host bridge
emacs/        GNU Emacs fork with the OHOS backend and bundled-ELF loader
renderer/     native per-frame renderer
scripts/      cross-build, runtime packaging, toolset and verification
third_party/  pinned sources, patches and build metadata
toolset/      tool manifests and toolset.json
docs/         architecture, build/deploy, capabilities and testing
```

## Limitations

- One main frame is the product path; multi-frame/child-frame support is blocked
  by current window APIs.
- Native modules and native-compilation are not enabled.
- The default toolset does not include OpenSSL CLI, curl CLI, ctags, jq or rsync.
- Dired shows numeric uid/gid because the system `/etc/passwd` contains
  malformed records.
- This is not a general Linux rootfs.  Tools must be built into the HAP.

## License and source

Homacs is free software under **GPL-3.0-or-later**.  The corresponding source is
this repository plus the [Emacs OHOS fork](https://github.com/harmonyos-emacs/emacs).
Third-party components and licenses are listed in
[`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md).

Homacs is an unofficial project, not affiliated with or endorsed by the Free
Software Foundation, the GNU project, or Huawei; “Emacs” and “HarmonyOS” are
used descriptively.  See [`NOTICE`](NOTICE).
