# REDMI K90 (annibale) 可用 GKI 编译手册（官方 KernelSU）

当前 `main` 分支构建**官方 KernelSU**（tiann/KernelSU）+ SUSFS + Droidspaces 容器配置。
所有步骤由 `scripts/build.sh` 统一驱动，本地和 GitHub Actions 共用同一套脚本。

已验证产物：`out/aosp-release/boot.img`（未压缩 Image）  
已验证启动：`fastboot boot boot.img`（`boot-lz4.img` 在 annibale 上不能引导）  
已验证 `uname -r`：`6.6.77-android15-8-4k`  
真机日志（当时在编译机上）：`/home/admin/log3/`

构建以 GitHub 仓库 + Actions 为准。不要把 `gki/`、`out/`、`third_party/` 提交进仓库。

---

## 1. 设备

| 项 | 值 |
|---|---|
| 机型 | REDMI K90 |
| 代号 | `annibale` |
| 内部型号 | `2510DRK44C` |
| 平台 | `sun` / SM8750 |
| 官方内核 | `6.6.77-android15-8-g4a507830d890-ab13636293-4k` |
| Android | 16（SDK 36） |
| 页大小 | **4K**。不要编 `kernel_aarch64_16k` |

目标：AOSP GKI **6.6.77**（官方同代）+ 内置官方 KernelSU + SUSFS + Droidspaces 容器配置 + `RFKILL=y` + ShirkNeko **默认 release** 对齐项。无 KPM（官方 KernelSU 没有 KPM，也不需要 kptools/kpimg）。

不要：网上通用 GKI zip、16K、Xiaomi OSS 当主构建、ZRAM LZ4KD、BBG、默认 BBR、一加补丁、刷我们编的 `system_dlkm*.img`。

---

## 2. 版本必须钉死

| 组件 | 值 |
|---|---|
| manifest 分支 | `common-android15-6.6`（这是 git branch，可以 `repo init -b`） |
| common tag | `android15-6.6-2025-03_r15` |
| 该 tag 的 commit | `4a507830d890`（和官方 uname 里的 hash 一致） |
| 内核版本 | `6.6.77` |
| KernelSU | `https://github.com/tiann/KernelSU`。默认**联动解析**：checkout 到 susfs 最新 sync 提交消息里的 tiann commit（10_ 与驱动按构造对齐）。`KSU_TAG` / `KSU_COMMIT` / CI `ksu_tag` 可手动指定。已验证配对：`v3.3.1 ↔ bd7d199a` |
| SUSFS | 上游 `https://gitlab.com/simonpunk/susfs4ksu.git` 分支 **`gki-android15-6.6`**（GitHub 镜像 `https://github.com/Ante0/susfs4ksu.git`，可用 `SUSFS_REPO` 覆盖）。默认跟随 HEAD；`SUSFS_COMMIT` / CI 输入可 pin。`10_` 打进官方驱动打开 SUSFS 菜单 |
| 构建目标 | 在 `gki/` 下：`tools/bazel run --lto=thin //common:kernel_aarch64_dist` |
| 并行 | 4 核约 15GB 内存用 `BUILD_JOBS=3`，thin LTO 大约 1–2 小时 |

`repo init -b android15-6.6-2025-03` 会失败：那是 tag 不是 branch。`scripts/steps/01-sync.sh` 已按「先 branch 再 pin tag」写好。

上游两侧都在动。默认联动解析自动对齐（susfs HEAD + 其 sync 点的 KSU），无需手动跟；手动 pin 任一侧时**要自己保证两侧配套**（susfs sync 点变了，旧 KSU pin 就可能对不上）。构建日志会打印两侧解析结果（`KernelSU ref` / `susfs`）。

---

## 3. 怎么编（按这个顺序）

工作根目录 `ROOT` = 本文件所在目录（clone 本仓库后的那一层，里面有 `BUILD-K90-GKI.md`、`scripts/`、`configs/`）。

新机器要求：

- x86_64 Linux，Debian / Ubuntu 22.04+（`deps` 用 apt）
- 能访问 `android.googlesource.com` 和 GitHub / GitLab
- 磁盘预留 **80GB+**（源码 + bazel 缓存 + 产物）
- 内存 **16GB** 比较稳，`BUILD_JOBS=3`、`LTO=thin`
- 完整 sync 大约 20–40GB，编一次大约 1–2 小时

### 3.1 同一台机器、树已经打过补丁，只重编

不要跑 `plan` / `sync` / `kernelsu` / `susfs`。先跑一遍 `config`（幂等），再编：

```bash
cd "$ROOT"
scripts/build.sh config
AOSP_DIST="$ROOT/out/aosp-release" BUILD_JOBS=3 LTO=thin \
  scripts/build.sh build
scripts/build.sh pack
```

### 3.2 全新系统：clone 本仓库之后从零拉源码

```bash
cd "$ROOT"
sudo scripts/build.sh deps
scripts/build.sh plan
scripts/build.sh sync
scripts/build.sh kernelsu
scripts/build.sh susfs
scripts/build.sh config
AOSP_DIST="$ROOT/out/aosp-release" BUILD_JOBS=3 LTO=thin \
  scripts/build.sh build
scripts/build.sh pack
```

也可以 `deps` 之后直接 `scripts/build.sh all`（等价于除 `deps` 外的全部步骤）。

顺序不能乱：`kernelsu` 克隆官方驱动、打 `10_` 打开 SUSFS 菜单；`susfs` 打 `50_` 并应用 SYSVIPC kABI 补丁；`config` 才合并 defconfig 片段并做 GKI 调优。只跑到 `sync` 就编，**bazel 会在缺 `rfkill.ko` 时失败**，或者编出 WiFi/蓝牙仍坏的包。

### 3.3 绝对不要

- **不要对已经打过补丁的树再跑 `scripts/build.sh sync`。**
  它会对 `gki/common` 执行 `git checkout --detach` 到干净 r15，本地 SUSFS / hide_stuff / defconfig 改动会被丢掉或 checkout 失败。
- 不要编 `//common:kernel_aarch64_16k`。
- 不要刷 `out/aosp-release/system_dlkm*.img`。只换 Image / boot。
- 不要用网上通用 6.6.x GKI，这台会闪屏。

---

## 4. 编之前用这张表核对

缺哪条补哪条，不要盲目重跑会改分支的脚本。

| 检查 | 期望 |
|---|---|
| `git -C gki/common log -1 --oneline` | 以 `4a507830d` 开头（工作区可以是脏的） |
| `awk '/^VERSION\|^PATCHLEVEL\|^SUBLEVEL/' gki/common/Makefile` | 6 / 6 / 77 |
| `gki/common/drivers/kernelsu` | 存在 |
| `gki/common/KernelSU` 检出状态 | detached（官方 tag 或 `KSU_COMMIT`），`git -C gki/common/KernelSU describe --tags` 应报 `v3.x.x`（非 tag 提交则为短 SHA） |
| `gki/common/include/linux/susfs.h` | 存在 |
| `grep ^CONFIG_RFKILL= gki/common/arch/arm64/configs/gki_defconfig` | `CONFIG_RFKILL=y` |
| `grep rfkill.ko gki/common/modules.bzl` | **没有**输出 |
| `gki/common/build.config.gki` | `POST_DEFCONFIG_CMDS=""` |
| `gki/common/BUILD.bazel` 里 `"kernel_aarch64":` 那段 | **没有** `protected_exports_list` |
| `gki/build/kernel/kleaf/impl/stamp.bzl` | `echo '-g4a507830d890'`（或 `SCMVERSION_SUFFIX` 指定的值），不是 `echo '-maybe-dirty'` |
| `gki/common/fs/proc/task_mmu.c` | 有 `show_vma_header_prefix_fake` 和 `jit-zygote-cache` |

`config` 会把后几条自动补上。

---

## 5. 脚本实际做什么

统一入口：`scripts/build.sh <command>`（`plan` / `deps` / `sync` / `kernelsu` / `susfs` / `config` / `build` / `pack` / `all` / `lint`）。

| 脚本 | 做什么 | 不会做 |
|---|---|---|
| `scripts/lib/versions.sh`（`plan`） | 解析 KernelSU/SUSFS 最终 ref，写入 `out/build.env`；CI 输出构建计划摘要 | 不克隆源码树 |
| `scripts/steps/00-deps.sh` | `apt-get` 装 git/repo/编译依赖；需要 **root** | 不装 bazel（用 `gki/tools/bazel`） |
| `scripts/steps/01-sync.sh` | `repo init` 分支 `common-android15-6.6`，sync，再把 `common` detach 到 tag `android15-6.6-2025-03_r15` | **会重置 common** |
| `scripts/steps/02-kernelsu.sh` | 克隆/reset 官方 KernelSU、写死 `KSU_VERSION`、打 `10_`（含旧版 `-Werror` fixup）、驱动挂接 | 不打 `50_`、不合并 defconfig |
| `scripts/steps/03-susfs.sh` | 克隆/pin susfs、复制 fs/include、打 `50_`（`--fuzz=3`）、打 SYSVIPC kABI 补丁 | 不含 hide_stuff / TTL / modules.bzl / stamp / protected_exports |
| `scripts/steps/04-config.sh` | 合并 `configs/defconfig.d/*.config`；删 `rfkill.ko`、关 check_defconfig、TTL/HL、去 protected_exports、去 maybe-dirty、hide_stuff。**可重复跑** | 不改源码分支 |
| `scripts/steps/05-build.sh` | 在 `gki/` 里 `tools/bazel run --lto=thin //common:kernel_aarch64_dist`，输出到 `AOSP_DIST` | 不 merge fragment（由 `config` 做） |
| `scripts/steps/06-pack.sh` | WildKernels AK3 + 未压缩 `Image` + `packaging/anykernel.sh.in` 模板 | 不打 KPM（官方 KernelSU 无此功能） |
| `scripts/lib/common.sh` | 路径、日志、`out/build.env` 读写、GitHub env/summary | — |
| `scripts/lib/patches.sh` / `susfs.sh` / `packaging.sh` | 统一 patch、susfs checkout、产物命名 | — |
| `scripts/lib/defconfig.py` / `strip_protected_exports.py` / `hide_stuff.py` | Python 辅助：合并配置、去 protected exports、hide_stuff 移植 | — |
| `scripts/lint.sh` | `bash -n`、`py_compile`，有 shellcheck 时一并跑 | — |

`build` 成功日志：

```
-- KernelSU: Git repo detected at ...
-- KernelSU version: 3xxxx
-- KernelSU Manager package name: me.weishu.kernelsu
-- SUSFS_VERSION: v2.3.0（10_/50_ 之后驱动侧输出）
```

产物目录里 **不应** 有 `rfkill.ko`。`System.map` 里应有 `rfkill_alloc`。

---

## 6. 为什么必须这样（不要改回去）

**通用 GKI 闪屏**  
网上 6.6.x / 16K / 带额外调度补丁的包，在这台 6.6.77 上会花屏。必须自己用 r15 编 4K。

**`RFKILL=y` 编进 Image**  
只 `fastboot boot` 自定义 Image 时，官方 `system_dlkm` 里的 `rfkill.ko` vermagic 对不上。`RFKILL=m` 时厂商 `cfg80211`/`btpower` 会 `Unknown symbol rfkill_*`，WiFi 和蓝牙一起挂。  
`RFKILL=y` 之后还要从 `modules.bzl` 删掉 `"net/rfkill/rfkill.ko",`，否则 bazel 报找不到该 ko。

编进去之后，开机日志里官方 ko 报 `exports duplicate symbol rfkill_alloc (owned by kernel)` 是正常的，不要再去装分区那份。

**SUSFS 靠 `10_` 打开**  
susfs4ksu 以官方 KernelSU 为基准维护：`10_enable_susfs_for_ksu.patch` 打进驱动后，官方 Kconfig 才有 `CONFIG_KSU_SUSFS*` 菜单；`50_` 的 GKI 代码靠 `CONFIG_KSU_SUSFS` 打开。联动解析保证 10_ 与驱动同代（susfs 的 sync 提交消息自带 tiann commit）。注意：50_ 现按官方 KernelSU 的符号接线，**别把它配其他 KernelSU 变体**（`my_setprocattr` 等符号只在官方 v3.x 有；旧 SukiSU 实验分支 2026-10-21 踩过）。

**关掉 check_defconfig**  
改了 `gki_defconfig` 以后，`gki/common/build.config.gki` 必须是 `POST_DEFCONFIG_CMDS=""`。`config` 会写。

**ShirkNeko 默认 release 对齐（`config` 做的）**
hide_stuff、TTL/HL、去掉 `-maybe-dirty`、去掉 `kernel_aarch64` 的 `protected_exports_list`。  
他们默认 **不开** 的我们也不开：ZRAM LZ4KD、BBG、`CONFIG_DEFAULT_BBR=y`、一加补丁。  
官方 GKI 里已经有 `CONFIG_TCP_CONG_BBR=y`，默认拥塞算法保持 cubic。  
`AUTO_ADD_SUS_*`、`TRY_UMOUNT`、`SUS_SU` 等键在 builtin Kconfig 里不存在，写了会被静默忽略——defconfig 里只保留真实生效的键（2026-09 起已清理）。

**hide_stuff 不能直接套官方 patch**  
`69_hide_stuff.patch` 基于旧 `task_mmu.c`，和现有 SUSFS 冲突。`scripts/lib/hide_stuff.py` 是移植版：maps 里藏 `lineage` / `jit-zygote-cache`。

**Droidspaces kABI**
`SYSVIPC`/`IPC_NS`/`POSIX_MQUEUE` 会移动 `task_struct` 中段（`sysvsem`/`sysvshm`），vendor 模块 CRC 失配直接 bootloop（K90 真机 6 轮二分 + Droidspaces-OSS 文档双重实证）。`configs/patches/sysvipc-kabi-6_7_8.patch` 把两字段挪进 `ANDROID_KABI` 预留位 6/7+8，布局不变；slot 不匹配时换同目录其他编号变体。`CFS_BANDWIDTH`/`CGROUP_PIDS` 改约四千符号 CRC、无补丁可救，**保持禁用**（放弃 `--cpus`/`--pids-limit`）。另需在管理器里关掉 SUSFS 的 "hide sus mounts for all processes"，否则容器起不来。

**不要刷 system_dlkm**  
厂商模块继续用机子上的 `vendor_dlkm`。

---

## 7. 产物

```
out/aosp-release/boot.img              ← 真机验证用这个（未压缩）
out/aosp-release/boot-lz4.img          ← AOSP 也打，annibale 上不能引导
out/aosp-release/boot-gz.img
out/aosp-release/Image
out/aosp-release/Image.gz
out/aosp-release/Image.lz4
out/KernelSU-<KSU_TAG>-annibale-aosp-6.6.77-4k-SUSFS-REL-AnyKernel3.zip
```

`<KSU_TAG>` 为解析出的 KernelSU tag；联动模式下若 commit 恰为 tag 则用 tag 名，否则用短 SHA。

不要和这些历史目录搞混（均已弃用）：

| 目录 | 状态 |
|---|---|
| `out/aosp`、`out/aosp-nosusfs` | 早期无 SUSFS |
| `out/aosp-susfs` | 有 SUSFS，仍是 `RFKILL=m`，WiFi/蓝牙坏 |
| `out/aosp-rfkill` | WiFi/蓝牙已好，还没有 hide_stuff / 去 dirty |

---

## 8. 验收

```bash
fastboot boot "$ROOT/out/aosp-release/boot.img"
```

```text
uname -r
# 必须：6.6.77-android15-8-g4a507830d890-4k
# 不要：maybe-dirty、16k、6.6.57、更高 6.6.x

dmesg | grep -E 'Unknown symbol|susfs_init|qca_cld3|bt_power_probe'
# 不应有 rfkill_* Unknown symbol
# 应有 susfs is initialized
# 应有 qca_cld3 / bt_power_probe

getprop wlan.driver.status            # ok
getprop wifi.active.interface         # wlan0
getprop debug.device.bluetooth_state  # 1
```

用户侧：WiFi 能开能连，蓝牙能开，震动不是高频乱震，KernelSU（官方管理器 me.weishu.kernelsu）显示工作中。

长期再用 AnyKernel3 或 `fastboot flash boot`。先备份官方 `boot.img`。zip 还没在这台机上刷过，优先继续用未压缩 `boot.img` 验证。

---

## 9. 日志噪声（不要因此重编）

- `rfkill: exports duplicate symbol rfkill_alloc (owned by kernel)`：已经内置。
- 官方 `bluetooth.ko` / `hci_uart.ko` / `nfc.ko` 装失败：小米走 `btpower` + QTI HAL / `NxpDrv`。
- `regulatory.db` / `wlan_mac.bin` 找不到：厂商驱动用自己的 ini / persist。
- `poll HPWR_DISABLED failed after stopped play`：开机校准，震动仍可用。
- `KernelSU: target type nsfs does not exist`（cmd 16/17）：Android 16 上已知。

真坏了才会有：`cfg80211: Unknown symbol rfkill_*`、`btpower: Unknown symbol rfkill_*`、`Failed to load WiFi driver`、`BluetoothHci: error INITIALIZATION_ERROR`、`com.android.bluetooth` 反复 died。

---

## 10. 当前包里有什么

有：6.6.77 4K 同代 GKI、内置官方 KernelSU、SUSFS（`SUS_PATH=n`，无 `SUS_SU` 此键）、`RFKILL` 内置、hide_stuff、TTL/HL、BBR 编进内核但默认 cubic、uname 无 dirty、去掉 protected exports、Droidspaces 容器配置。

本分支追加 **Droidspaces 容器配置**（对照 Droidspaces-OSS 官方 GKI 文档，键在 `configs/defconfig.d/30-droidspaces.config`）：PID_NS / SYSVIPC / IPC_NS（必需）、DEVTMPFS（--hw-access）、POSIX_MQUEUE / MACVLAN / IP6_NF_NAT / IP6_NF_TARGET_MASQUERADE / USER_NS（容器与网络增强）。

**关键：`SYSVIPC` 系会移动 task_struct ABI（sysvsem/sysvshm），vendor 模块 CRC 失配直接 bootloop**。解法 = `configs/patches/sysvipc-kabi-6_7_8.patch`（`susfs` 步骤自动应用：两字段挪进 ANDROID_KABI 预留位，布局不变）；slot 不匹配时换同目录其他编号变体。`CFS_BANDWIDTH`/`CGROUP_PIDS` 改约四千符号 CRC、无补丁可救，**保持禁用**（放弃 --cpus/--pids-limit）。另需在管理器里关掉 SUSFS 的 "hide sus mounts for all processes"，否则容器起不来。

没有：KPM（官方 KernelSU 无此功能）、ZRAM 魔改、BBG、默认 BBR、一加补丁、小米未开源 DTS/驱动。

官方 Kconfig 没有 `KSU_MANUAL_SU`（那是 SukiSU 特有）；有 `KSU_DISABLE_MANAGER`/`KSU_DISABLE_POLICY` 但默认 n，不写。官方管理器包名 `me.weishu.kernelsu`。

---

## 11. 仓库里不要放什么

构建以这个 GitHub 仓库 + Actions 为准。源码、clang、bazel、SUSFS、AnyKernel3 都在 runner 上按脚本重新拉。

不要提交：

| 路径 | 原因 |
|---|---|
| `gki/` | AOSP 整树，几十 GB，`sync` 会重新拉 |
| `third_party/` | `susfs`/`pack` 会重新 clone |
| `out/` | 产物，每次构建重新生成 |
| `logs/` | 本地日志，不是构建输入 |
| `__pycache__/` | Python 编译缓存 |

## 12. 给下次的最短指令

1. 新机器：clone 本仓库，`sudo scripts/build.sh deps`，然后 `scripts/build.sh all` 或按第 3.2 节逐步跑。
2. 旧机器已有打过补丁的 `gki/common`：跑第 3.1 节（`config` → `build` → `pack`）。
3. 用第 4 节表核对。
4. `fastboot boot "$ROOT/out/aosp-release/boot.img"`，按第 8 节验收。
5. 不要重跑 `sync`，不要编 16K，不要刷 system_dlkm。
