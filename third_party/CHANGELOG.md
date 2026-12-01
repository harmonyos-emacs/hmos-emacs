# third_party 变更记录

## 2026-11-27（NODE）
- 新增 **Node.js 24.9.0**（MIT）归档
  `third_party/src/node-v24.9.0.tar.xz`；
- configure 支持 `--dest-os=openharmony`；N0 被 OHOS clang 15/libc++
  的 C++20 ranges 与 zlib ARM CRC 阻塞，需更新工具链后继续。

## 2026-11-26（OPENSSL/OPENSSH）
- 新增 **OpenSSL 3.0.16**（Apache-2.0）与 **OpenSSH 9.9p1**（BSD）归档；
- `scripts/build-ohos-openssl.sh` 构建 static libcrypto；
- `scripts/build-ohos-openssh.sh` 仅构建 `ssh` client，静态链 OpenSSL；
- OHOS app uid 不在 `/etc/passwd`：patch `ssh.c` 合成 passwd、`misc.c` 的
  tilde 展开回退到 `$HOME`；
- SSH `git ls-remote` 已在设备上通过。

## 2026-11-26（CURL/HTTPS）
- 新增 **libcurl 8.11.1**（MIT）：归档 `third_party/src/curl-8.11.1.tar.xz`，
  `scripts/build-ohos-libcurl.sh` 用已有 GnuTLS 静态链构建 static libcurl；
- Git 重编去掉 `NO_CURL`，新增 `git-remote-http`/`git-remote-https` HAP lib + stub；
- 本地 HTTPS clone + 自签 CA 通过（TLS 校验开启）。

## 2026-11-24（BUSYBOX）
- 新增 **BusyBox 1.37.0**（GPL-2.0-only，静态多调用二进制）：
  归档 `third_party/src/busybox-1.37.0.tar.bz2` 入库，
  `scripts/build-ohos-busybox.sh` 用固定
  `app/native-exec/busybox-ohos.config` 交叉编译为
  `app/entry/libs/<abi>/libohos_exec_busybox.so`，并为每个 applet 生成
  `runtime/libexec` stub；
- OHOS 头兼容 `app/native-exec/busybox-compat/linux/socket.h`；
- 配置关闭 `FEATURE_SUID`（避免 seccomp SIGSYS），启用
  `FEATURE_SH_STANDALONE`/`FEATURE_PREFER_APPLETS`；
- 新增 sqlite3 CLI 构建（复用已入库 amalgamation，不改版本）：
  `scripts/build-ohos-sqlite3-cli.sh` → `libohos_exec_sqlite3.so` + stub；
- 新增 **git 2.47.1**（GPL-2.0-only）：归档
  `third_party/src/git-2.47.1.tar.xz` 入库，`scripts/build-ohos-git.sh`
  构建本地 VC 单二进制；关闭 remote helper/curl/openssl/expat/gettext/
  pthreads/Perl/Python/Tcl；
- release profile4 自检 41/41（含 busybox / ash / sqlite3 / git）。

## 2026-11-19（BUILD-UNIFIED）
- 依赖统一：新增 **gmp 6.3.0、nettle 3.9.1（含 hogweed）、libtasn1 4.19.0、
  libunistring 1.2、ncurses 6.5、GnuTLS 3.8.9**，归档入库；
  `scripts/build-ohos-deps.sh` 按 gmp → nettle → tasn1 → unistring →
  ncurses → gnutls 顺序离线构建到 `build/deps/<abi>`；
- 所有依赖安装前缀从 `third_party/ohos/<abi>` 迁到 `build/deps/<abi>`；
- 解包源码从 `third_party/src` 迁到 `third_party/build/`（gitignore）；
- 删除 `HOST_SYSROOT`、`OHOS_DEPS`、`RUNTIME_STAGE` 三个机器级输入；
  runtime 改由 `scripts/build-runtime-stage.sh` 从本仓库组装。

## 2026-11-18
- 新增 **libxml2 2.12.10**（MIT，`libxml-parse-html-region` / Eww HTML 解析）；
  归档 `third_party/src/libxml2-2.12.10.tar.xz` 入库，版本/URL/sha256 见
  `versions.json`，由 `scripts/build-ohos-libxml2.sh` 离线交叉编译；
- 新增 **SQLite 3.54.1 amalgamation**（Public Domain，`sqlite-open` /
  `sqlite-execute` / `sqlite-select`）；归档
  `third_party/src/sqlite-amalgamation-3540100.zip` 入库，编译宏固定为
  THREADSAFE/COLUMN_METADATA/FTS5/RTREE + `SQLITE_OMIT_LOAD_EXTENSION`；
- `scripts/build-ohos-imaging.sh all` 会把 libxml2/sqlite3 委托给各自脚本。

## 2026-11-04
- 初始建立：libpng 1.6.44（png），NDK 交叉编译通过；
- 去掉 libXpm（依赖 Xlib，sysroot 无 X11 头文件）——按项目决定不再支持 XPM；
- SVG 选型定为 **nanosvg**（单头文件、zlib 许可、无外部依赖），已按内容哈希固定并入库；
  放弃 librsvg（需要 GLib/Pango/Cairo/GDK-Pixbuf + meson）与 resvg（需要 rustc）。
