# Homacs 1.0.4 变更与发布说明

| 项 | 内容 |
| --- | --- |
| 基线 | `cbfc1a6`（Homacs: init commit） |
| 当前 HEAD | 本分支 tip（见 `git log`） |
| Emacs 子模块 | `4ea13b4` → `7a72efe` |
| 应用 | `emacs.hmos.org` 1.0.4，`arm64-v8a` |
| 默认 release | profile4，无 Node/DSH |
| Toolset | 9 tools / 375 stubs，`toolset verify` 0 errors |

## 1. 提交序列

本分支按可直接上游审查的粒度组织：

```text
0f80d81 bundled ELF: run app-private tools as signed HAP libraries
b69f8f8 toolset: add busybox 1.37.0 applets
59dd017 toolset: add the sqlite3 CLI
f7e9738 toolset: add git 2.47.1
017a440 toolset: add git HTTPS and SSH transport
968a6ef toolset: add GNU make 4.4.1
088d7a9 toolset: add file/libmagic 5.45
fdcb857 toolset: add zip 3.0
9f9db18 toolset: add zstd 1.5.6
27c53e7 toolset: add the manifest and verifier
a8b737c docs: document the bundled ELF runtime and release
b1eb562 emacs: add the bundled ELF selftest
```

Emacs 子模块只保留两个提交：

```text
ad1942b ohos: add the bundled ELF runtime
7a72efe ohos: add the bundled ELF selftest
```

测试提交只包含 `etc/ohos-bundled-elf-selftest.el`，不混入运行时改动。

## 2. 代码修改

### 2.1 Bundled ELF 与 exec shim（`0f80d81`）

- `emacs/src/ohosproc.c`：用户态 loader 从签名 HAP lib 映射 PT_LOAD；
- `emacs/src/callproc.c`：子进程接入 bundled ELF loader；
- `app/native-exec/exec-shim`：execve/execvp/posix_spawn/vfork、PATH
  解析、`/bin/sh` 重定向、`LD_PRELOAD`；
- 动态 PIE、静态 PIE、静态 ET_EXEC、`#!` 脚本、pty、信号、退出码；
- 宿主机 / qemu-user / 设备三套 loader 验证。

### 2.2 三方工具（每个工具一个提交）

| 提交 | 工具 |
| --- | --- |
| `b69f8f8` | busybox 1.37.0（364 applets，ash） |
| `59dd017` | sqlite3 3.54.1 |
| `f7e9738` | git 2.47.1 |
| `017a440` | curl/GnuTLS + OpenSSH 9.9p1 + askpass |
| `968a6ef` | GNU make 4.4.1 |
| `088d7a9` | file 5.45 / libmagic |
| `fdcb857` | zip 3.0 |
| `9f9db18` | zstd 1.5.6 |

### 2.3 Toolset 元数据（`27c53e7`）

- `toolset/toolset.json`；
- 每个工具的 `tool.json`；
- `scripts/toolset/verify.sh`：stub/lib、NEEDED、构建路径、体积；
- `runtime/toolset.json`。

当前清单：

```text
busybox  git  ssh  sqlite3  exec-shim  make  file  zip  zstd
```

验证结果：

```text
toolset verify: 9 tools, 375 stubs, 22574800 bytes, 0 errors
```

### 2.4 Emacs 行为修改（`ad1942b`）

- 默认 `shell-file-name` 指向 bundled ash；
- grep/find/ls 指向 bundled busybox；
- VC 使用 bundled git；
- `term.el` 的 stty wrapper 使用 `ohos-term-shell`，不再硬编码 `/bin/sh`；
- Dired 使用 `ls -aln`，避免 OHOS `/etc/passwd` malformed record 导致
  `*ls error*`。

## 3. Release 特性

- 原生 Emacs GUI（`window-system=ohos`），单 frame 产品路径；
- 文本/CJK/光标/菜单/触摸/剪贴板/拖放/PNG/SVG；
- 签名 HAP lib + `runtime/libexec` stub 的外部命令模型；
- shell/Dired/VC/编译前置/文件识别/归档；
- Git HTTPS + SSH transport；
- 工具 manifest/verify 与设备自检；
- 默认包不含 Node/DSH。

## 4. 验证与限制

- `toolset verify`：0 errors；
- 设备自检脚本包含 loader、exec shim、pty、shell、term、Dired、make、
  file、zip/zstd 用例；重组后源码共 56 项自检，需在最终 HAP 上重建确认。
- Dired owner/group 显示数字 uid/gid，这是规避系统 passwd 异常记录的
  预期行为。
- 默认不提供 Node/DSH、OpenSSL CLI、curl CLI、ctags、jq、rsync；
- app-data 任意 ELF/`.node` 在 release 不可执行/加载；
- 多 frame/child frame、native-compilation、modules 仍不可用。

## 5. 上游准备说明

- `docs/tasks/` 不进入本分支；
- 规划性 commit 已移除，只保留实现、构建、测试和面向用户的文档；
- Node/DSH 实验不再作为提交序列的一部分；
- 每个三方工具独立提交，测试从运行时改动中分离。
