# Bundled ELF 架构：让 Emacs 调用随 App 分发的命令

| 项 | 内容 |
| --- | --- |
| 状态 | 已实现；release profile4 54/54（2026-11-27）；宿主机 + qemu-user 两套离线验证 |
| 入口 | `emacs/src/ohosproc.c`、`app/native-exec/exec-shim/` |
| 任务背景 | [tasks/bundled-elf.md](tasks/bundled-elf.md) |
| 相关 | [emacs-architecture.md](emacs-architecture.md) §19、[tasks/workflow-matrix.md](tasks/workflow-matrix.md) |

本文只描述**当前实现**，不重复历史沙箱探针和任务过程。

## 1. 目标与边界

目标：Emacs 的 `call-process` / `start-process` / `make-process` 能执行
随 HAP 分发的命令，并保持 argv/env/cwd、stdio、退出码/信号、同步/异步和
子进程再执行的基本语义。

边界：

- 只执行**我们签名的 HAP native lib**，以及系统镜像程序；
- 不执行 app 数据目录里的任意 ELF；
- 不是“任意 Linux 二进制兼容层”；静态第三方工具、server 端组件不在范围内；
- 所有 bundled 命令必须是 aarch64-linux-ohos ABI。

## 2. 总体结构

```text
runtime/libexec/<name>            文本 stub（可执行位，仅用于路径发现）
  OHOS-BUNDLE/1
  libohos_exec_<name>.so
          │
          ▼
app/entry/libs/arm64-v8a/libohos_exec_<name>.so   签名 HAP lib
          │
Emacs spawn / exec shim
  └─ 文件映射 ELF + 动态解释器 + 构造栈/auxv + 跳入口
```

命令分为两类：

- **Emacs 直接 spawn**：`vc-git`、`rgrep`、`dired`、`compile` 等；
- **工具内部再 exec**：ash 执行 `git`/脚本、git 执行 helper、ssh 执行
  `git-upload-pack` 等。这一类需要通用 exec shim。

## 3. 一级执行路径

```text
call-process / start-process / make-process
  → emacs_spawn()
      ├─ 解析 argv[0]：绝对路径 / 相对路径 / PATH / EMACSPATH
      ├─ 目标在 /data/storage 且是 stub / ELF / #! 脚本？
      │    ├─ 否 → 原系统路径（/system/bin 不受影响）
      │    └─ 是 → fork()
      │         → child_setup()
      │              → ohos_exec_bundled()
      │                   ├─ 先 execve；系统程序/解释器走内核
      │                   ├─ stub → 读目标 lib 名 → 映射 HAP lib
      │                   └─ shebang → 解析解释器
```

关键点：

- `ohos_bundled_program_p()` 和 `ohos_exec_bundled()` 都会解析裸名；
  保留原始 `argv[0]`，busybox applet 分发不受影响；
- 只有目标路径在 app data 下才进入 loader；系统程序完全走原来的
  `posix_spawn`/`execve`；
- loader 在 fork 的子进程里运行，不共享 Emacs 线程的锁。

## 4. 命令仓库与 stub

- `runtime/libexec` 是**命令仓库**：每个名字是一个 0755 文本 stub；
- stub 只包含 `OHOS-BUNDLE/1` 和 `libohos_exec_<name>.so`，不会被当作代码映射；
- lib 名做白名单校验：`libohos_exec_` 前缀、叶子名、`.so` 结尾；
- `exec-path`/`PATH` 的 `X_OK` 语义不变；
- 同名命令冲突时保留自研工具，busybox 版本通过 `busybox <applet>` 调用。

## 5. loader

`ohos_load_bundle_image()` 做用户态 ELF 加载：

- 读取 ELF header/program headers，校验架构/小端/类型；
- 预留 `PROT_NONE` 地址范围；每个 `PT_LOAD` 从签名文件
  `mmap(fd, RX/RW, MAP_FIXED)`；
- `.bss` 用匿名 RW；校验 W^X、页重叠、`PT_GNU_STACK`；
- 动态 PIE：文件映射 `PT_INTERP`，缺省回退
  `/system/lib/ld-musl-<arch>.so.1`；设置 `AT_BASE`/`AT_PHDR`；
- 构造内核同款初始栈：argc/argv/envp/auxv、`AT_RANDOM`、
  `AT_ENTRY`、`AT_HWCAP` 等；
- auxv 先从 `/proc/self/auxv` 继承父进程条目，再覆盖 loader 负责的
  那些（`AT_PHDR`/`AT_ENTRY`/`AT_BASE`/`AT_EXECFN`/`AT_RANDOM`/…）；
- 关闭继承 fd、重置信号/altstack，跳入口；
- `LD_LIBRARY_PATH` 加入 bundle lib 目录，解析 `libc++_shared.so` 等。

支持：动态 PIE、动态非 PIE（ET_EXEC + `PT_INTERP`）、static PIE、静态
ET_EXEC、`#!` 脚本。非 ELF 明确失败，不进入匿名可执行内存。

架构相关部分集中在文件顶部的 `OHOS_ELF_MACHINE` /
`OHOS_DYNAMIC_LINKER` / `OHOS_BUNDLE_LIBS` 和 `ohos_jump()`：aarch64 用
`mov sp; br`，x86_64 用 `mov rsp; jmp *`。loader 因此与设备无关，可以在
普通 Linux 宿主机上直接运行（见 §13）。

## 6. 通用 exec shim

一级 loader 只能覆盖 Emacs 自己的 spawn；工具内部的 `execve` 仍然会被
沙箱拒绝，因此动态 bundled 工具会注入：

```text
LD_PRELOAD=/data/storage/el1/bundle/libs/arm64/libohos_exec_preload.so
```

`libohos_exec_preload.so`：

- 拦截 `execve`/`execv`/`execvp`/`execvpe`/`posix_spawn`/`posix_spawnp`；
- 按 `PATH`/`EMACSPATH` 解析裸名，读 stub，映射目标 HAP lib；
- `/bin/sh` 重定向到闭环 ash；
- 系统 fallback 清理 `LD_PRELOAD`/`LD_LIBRARY_PATH`，避免把 shim 注入
  系统程序；
- `vfork` 改为 `fork`，避免共享地址空间被新映像破坏；
- 子进程继承 `LD_PRELOAD`，因此可以继续 exec 闭环内命令。

限制：

- 静态工具不能 preload；busybox 已改为动态构建；
- `posix_spawn` 只实现 `file_actions/attr == NULL`，非 NULL 回退 libc；
- 直接 syscall 的 exec、未被注入的系统子进程仍绕过 shim。

## 7. 进程语义

- `fork()` 后由目标程序接管，PID 就是 Emacs 记录的进程号；
- stdin/stdout/stderr 在 fork 前 dup2；loader 保留 0/1/2；
- 关闭继承 fd、重置信号，模拟 exec；
- 退出码/信号由 `waitpid` 回收；`signal-process`/`delete-process` 正常；
- 支持 pty/pipe、同步/异步、并发；
- 工具可继续 fork/exec：系统程序走内核，闭环内命令走 shim。

## 8. 构建与打包

```text
scripts/build-native-exec.sh
  ├─ 自研工具 → HAP lib + stub
  ├─ busybox（动态）→ HAP lib + 每个 applet 一个 stub
  ├─ sqlite3 CLI
  ├─ git + upload-pack/receive-pack + remote-http(s)
  ├─ libcurl（static GnuTLS）/ OpenSSH（static OpenSSL）
  ├─ exec shim（libohos_exec_preload.so）
  └─ manifest + runtime/libexec stub
```

- HAP lib：`app/entry/libs/<abi>/libohos_exec_*.so`，随 HAP 签名；
- stub：`build/native-exec/<arch>/` → runtime tar 的 `libexec/`；
- 工具、stub、shim 一次构建，版本/许可证见 `third_party/`；
- 不在 HAP libs 放 sysroot `libz.so`（链接 stub 会遮蔽系统 zlib）。

## 9. 安全不变量

1. 可执行页只来自签名 HAP lib 或系统镜像；
2. release 不创建匿名可执行内存；
3. stub 只能指向白名单 HAP lib，不能带路径；
4. 不执行 app data ELF；不把用户路径传给 loader；
5. 系统 fallback 清理注入变量；
6. 不使用 `MAP_ANONYMOUS|PROT_EXEC`；
7. 工具以普通 app 权限运行，不 setuid。

第 1、2 条有可执行证据：`EMACS_OHOS_LOADER_AUDIT=1` 时，子进程在跳转
前读 `/proc/self/maps`，发现匿名可执行映射就拒绝启动（退出码 93）。真机
自检项 `loader-audit` 检查该子进程的 stderr，确认审计确实执行且没有违规。

## 10. 当前组件

- busybox/ash（动态多调用，applet NOEXEC）；
- sqlite3 CLI；
- git 2.47.1 + upload-pack/receive-pack + remote-http/https；
- OpenSSH ssh client；
- GIT_ASKPASS helper；
- 自研 smoke/test 工具（hello、spawn、exec-parent 等）。

## 11. 优点

- **原生性能**：直接文件映射执行，无 QEMU/解释器开销；
- **签名边界清晰**：只运行签名 HAP lib，符合 app sandbox；
- **Emacs 语义保持**：argv/env/cwd、stdio、pty、退出码、信号、异步进程；
- **可组合**：shim 让 ash、git helper、ssh 等二级/三级 exec 可用；
- **可复现**：固定版本、固定构建脚本、离线 runtime；
- **包体可控**：相比 Linux VM/QEMU 更小，无 guest 内核；
- **工具链自由**：可把 busybox/git/sqlite3/ssh 等原生构建进来。

## 12. 缺点/风险

- **复杂度高**：loader、stub 仓库、preload shim、环境变量、构建链；
- **不是完整 POSIX 执行模型**：只覆盖 libc exec 边界，直接 syscall/系统
  子进程/静态工具仍有缺口；
- **调试困难**：`ash: Permission denied`、stub 被当脚本、`/proc/self/exe`
  指向宿主等错误不直观；
- **静态第三方工具不支持**：不能 preload，需重链/补丁；
- **fork 审核限制**：手机 release 的 fork/fork+exec 有额外审核风险；
- **HAP 体积/许可证**：libcurl、GnuTLS、OpenSSL、OpenSSH、busybox、git；
- **安全面扩大**：preload 注入、helper 解析、PATH 查找、凭证/known_hosts；
- **仅受控工具集**：不是任意 Linux 二进制兼容层；
- **测试矩阵大**：每类工具都要验证一级/二级 exec、系统 fallback、shell；
- **第二架构未上机**：x86_64 能完整构建，但本机没有 x86_64 OHOS 设备，
  该架构只有构建验证和宿主机执行验证。

## 13. 验证层次

loader 与设备无关，所以验证分三层：

| 层 | 手段 | 覆盖 | 结果 |
| --- | --- | --- | --- |
| 逻辑 | `scripts/host-loader-test/run-host-test.sh`（Linux x86_64，主机编译器） | 全部 ELF 形式、argv/env、退出码、失败路径、映射审计 | `pass=13 fail=0` |
| 逻辑（aarch64） | `scripts/host-loader-test/run-qemu-aarch64-test.sh`（OHOS 工具链 + qemu-user） | 静态形式、退出码、`#!`、失败路径 | `pass=8 fail=0` |
| 沙箱 | 真机 `aa start ... --ps demo selftest` | 真实 app 沙箱、release/debug 签名、busybox、git、sqlite3、exec shim、映射审计 | release `pass=54 fail=0`，debug `pass=54 fail=0` |

设备报告由 ArkTS 页面按行写入 hilog（tag `selftest`），因此
`scripts/verify-bundled-elf.sh --device` 能自动判定，不需要截图。

## 14. 结论

这套架构的本质是：

> **在 app sandbox 内，用“签名 HAP lib + 用户态 ELF loader + libc exec
> shim”模拟出受控的 exec 语义，而不是依赖内核 execve。**

它适合“Emacs + 精选原生工具集”，不适合承诺“任意 Linux 工具链”。
如果要覆盖任意 ELF/x86_64/完整 Linux 进程语义，应选 QEMU 用户态或真正的
Linux 环境，而不是继续扩展这个 shim。
