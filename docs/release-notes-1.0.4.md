# Homacs 1.0.4 变更与发布说明

| 项 | 内容 |
| --- | --- |
| 基线 | `cbfc1a6`（Homacs: init commit，2026-10-28） |
| 当前 HEAD | `633c544` |
| Emacs 子模块 | `4ea13b4` → `58df01b` |
| 应用 | `emacs.hmos.org` 1.0.4，`arm64-v8a` |
| 默认 release | profile4，无 Node/DSH，HAP 约 64 MB |
| 设备自检 | **58/58**（profile4） |
| Toolset | 9 tools / 375 stubs，`toolset verify` 0 errors |

## 1. 范围

本文整理 `cbfc1a6..HEAD` 的 root 仓库代码修改，以及 Emacs 子模块
`4ea13b4..58df01b` 的修改。只列代码/构建/测试提交；纯规划文档单独归类。

## 2. Root 仓库代码修改

### 2.1 Bundled ELF 与 exec shim

| 提交 | 内容 |
| --- | --- |
| `09c0974` | 用户态 ELF loader：app 私有 ELF 不再依赖 `execve` |
| `80f7a1a` | 工具改为签名 HAP native lib，`runtime/libexec` 只放 stub |
| `03181fa` | busybox 1.37.0 作为第三方 HAP applet 集 |
| `e27799a` | busybox 按请求的 ARCH 交叉构建 |
| `a160bdb` | ash 成为默认 shell，允许 ash 内直接运行 applet |
| `df5d88f` | runtime 打包前先构建 native-exec |
| `b6b2157` | P0 busybox 命令默认值 |
| `34ab10a` | P1 sqlite3 CLI 作为 bundled HAP 工具 |
| `de3448f` | P2 本地 git 作为 bundled HAP 工具 |
| `6da541c` | W0 matrix 冻结 + W1 bare-name PATH 解析 |
| `7e51f1d` | 动态 exec shim（`LD_PRELOAD`、`/bin/sh` 重定向、vfork、posix_spawn） |
| `583fc11` | 三级嵌套 exec 验证 |
| `2a4ee7d` | W2 helper、git templates、非交互 editor 处理 |
| `a1f897b` | libcurl + `git-remote-http`（GnuTLS） |
| `1fc0584` | OpenSSH 客户端（Git SSH transport） |
| `f13efe9` | 非交互 `GIT_ASKPASS` |
| `4289f95` | OHOS 下 `io_uring_setup` 返回 `ENOSYS`，避免 seccomp SIGSYS |
| `2249064` | 宿主机 / qemu-user / 设备三套 loader 验证 |
| `5a8be3a` | `check-abi` 按 ARCH 映射 HAP ABI 目录 |
| `e6933d0` | 禁止把 x86_64 HAP 安装到 aarch64 设备 |
| `1b1b253` | bundled ELF 验证先卸载再安装 |

### 2.2 Toolset Closure

| 提交 | 内容 |
| --- | --- |
| `7a41d20` | `toolset/toolset.json`、P0 `tool.json`、`scripts/toolset/verify.sh`、`runtime/toolset.json` |
| `cb0ffd2` | GNU make 4.4.1 构建/打包/manifest/设备测试 |
| `5e3122d` | file 5.45、zip 3.0、zstd 1.5.6 构建/打包/manifest/设备测试 |

当前 P0/P1 清单：

```text
busybox (364 applets)  git 2.47.1  ssh 9.9p1  sqlite3 3.54.1
exec-shim  make 4.4.1  file 5.45  zip 3.0  zstd 1.5.6
```

验证：

```text
toolset verify: 9 tools, 375 stubs, 22574800 bytes, 0 errors
```

### 2.4 构建/验证基础设施

| 提交 | 内容 |
| --- | --- |
| `2249064` | `scripts/host-loader-test`、qemu-user、设备 selftest 入口 |
| `9c8f8d6` | 更新验收数字/入口 |
| `5a8be3a` | check-abi ARCH→ABI |
| `e6933d0` | 设备 ABI 安装保护 |
| `1b1b253` | 设备验证卸载旧包 |

## 3. Emacs 子模块修改

| 提交 | 内容 |
| --- | --- |
| `4a1bb2e` | `src/ohosproc.c` 用户态 loader |
| `4dad157` | 从签名 HAP lib 文件映射 PT_LOAD |
| `9b615f6` | busybox applet selftest |
| `b9cafa2` | bash/ash 默认 shell 指向 bundled ash |
| `5b32ee2` | grep/find/ls 默认指向 bundled busybox |
| `810f676` | sqlite3 CLI 自检 |
| `885c8db` | 本地 VC 使用 bundled git |
| `1c2b520` | bare-name 通过 PATH 解析后再加载 |
| `7261702` | 注入 exec shim，验证二级 spawn |
| `e3f4a94` | 三级嵌套 exec |
| `fd4ef2c` | git templates，禁止启动 editor server |
| `b3295b4` | Node/npm 自检（可选夹具） |
| `b1755f2` | 最小 N-API addon 自检 |
| `d6b5d62` | 无 Node stub 时跳过 Node 检查 |
| `787d05d` | GNU make 自检 |
| `c6dcf7f` | loader 可移植/可审计 |
| `56d9d95` | exec shim mapping audit 自检 |
| `9ce4503` | `term.el` stty wrapper 使用 bundled ash |
| `58df01b` | Dired 使用 `-aln`，回避 malformed `/etc/passwd` |

## 4. Release 特性（默认 1.0.4）

### 4.1 Emacs / GUI

- GNU Emacs 在 HAP 进程内以原生 GUI frame 运行（`window-system=ohos`）；
- OHOS surface + per-frame renderer：文本、CJK、光标、鼠标/触摸、菜单、
  滚动、剪贴板、通知、拖放、PNG/SVG；
- 单 frame 为产品路径；多 frame/child frame 仍 BLOCKED；
- 系统 IME 直连 surface。

### 4.2 外部命令

- `runtime/libexec` 中每个命令是 stub，实际代码在签名 HAP native lib；
- 支持动态 PIE/静态 PIE/静态 ET_EXEC/`#!` 脚本；
- 支持 stdin/stdout/stderr、退出码、信号、同步/异步、pty、fork/exec；
- 默认 shell：bundled busybox ash；
- `term`/`shell` 的 `stty` wrapper 使用 bundled ash；
- Dired 使用 busybox `ls -aln`，不依赖系统 `/etc/passwd`。

### 4.3 工具清单

| 类别 | 工具 |
| --- | --- |
| Shell/文本 | busybox 1.37.0（ash、ls、cat、grep、sed、awk、find、tar、xz、unzip、less、tree、wget 等 364 applets） |
| 数据 | sqlite3 3.54.1 |
| VCS | git 2.47.1（init/add/commit/log/diff/status、file:// clone、helper/templates） |
| 传输 | git-remote-http（GnuTLS）、ssh 9.9p1、GIT_ASKPASS、CA bundle |
| 构建 | GNU make 4.4.1 |
| 文件识别 | file 5.45 / libmagic |
| 归档 | zip 3.0、zstd 1.5.6 |

### 4.4 验收

- release profile4 设备自检 **58/58**；
- `toolset verify` 0 errors；
- 默认 HAP 约 64 MB；
- 宿主机 loader + qemu-user + 设备三套验证；
- Dired / term 专项自检通过。

## 5. 行为差异与注意

- Dired owner/group 显示数字 uid/gid，因为 OHOS `/etc/passwd` 存在 6/8 字段
  异常记录；使用 `ls -n` 避免 `bad record`。
- 系统 `/bin/sh` 不能直接执行 HAP stub；`term` wrapper 必须使用 bundled ash。
- 
- app-data 中任意 ELF/`.node` 在 release 不能执行/加载；只允许签名 HAP lib。
- `io_uring_setup` 在 OHOS seccomp 下返回 `ENOSYS`。

## 6. 未完成 / BLOCKED

- OpenSSL CLI：当前 OpenSSL 配置 `no-apps`，未提供 CLI；
- curl CLI：现有二进制含构建主机路径，未满足 verify；
- ctags / jq / rsync：未开始；
- file clean-build magic 生成路径待复核；
- 
- 
- 多 frame / child frame、native-compilation、modules 仍不可用。

## 7. 根提交索引（代码/构建/测试）

```text
09c0974 80f7a1a 03181fa e27799a a160bdb df5d88f b6b2157 34ab10a
de3448f 6da541c 7e51f1d 583fc11 2a4ee7d a1f897b 1fc0584 f13efe9
4289f95 7a41d20 cb0ffd2
2249064 5a8be3a e6933d0 1b1b253 5e3122d
```

规划/文档提交（不改变产品行为）：

```text
8c672a9 3fb3de2 dd6e1d1 7c29dfc e52d82e 5afdcff 3a7ac95 7d6e975
7fb5936 2a951cc d10a4fb 2b5786b 29f3af9 4d85e88 4894594
c51415e 4640597 2b55aa5 62ec448
```

Emacs 子模块：`4a1bb2e .. 58df01b`，共 20 个提交，见 §3。
