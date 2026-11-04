#!/usr/bin/env bash
set -euo pipefail

# 官方 KernelSU（tiann/KernelSU）in-tree 集成 + SUSFS。
# susfs4ksu 每次 "Sync with the official KernelSU main repo" 提交的消息里都写明
# 对应的 tiann commit。默认策略（联动解析）：susfs 跟 HEAD，KSU checkout 到其
# 最新 sync 点 —— 10_ 与驱动按构造对齐（susfs 作者就是拿那个点验证补丁的）。
# 手动覆盖：KSU_TAG / KSU_COMMIT 指定驱动侧，SUSFS_COMMIT pin susfs 侧；
# 任一驱动侧输入生效即跳过联动解析。
# 流程：clone susfs（并解析）→ clone KernelSU 到解析点 → 10_ 补丁打进驱动
#      → symlink/Makefile/Kconfig 挂接 → defconfig fragment
#      → susfs fs/include + 50_ 补丁 → 打开 SUSFS 菜单。
# 官方 v3.x kernel/ 目录同时带 Kbuild（in-tree）与 Makefile（LKM 独立构建），
# in-tree 走 Kbuild，集成方式与官方 setup.sh 同构。

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
# shellcheck source=lib/ksu_zip_prefix.sh
. "${ROOT}/scripts/lib/ksu_zip_prefix.sh"

KERNEL_ROOT="${ROOT}/gki/common"
KSU="${KERNEL_ROOT}/KernelSU"
KSU_REPO="${KSU_REPO:-https://github.com/tiann/KernelSU.git}"
KSU_TAG="${KSU_TAG:-}"
KSU_COMMIT="${KSU_COMMIT:-}"
SUSFS_DIR="${ROOT}/third_party/susfs4ksu"
SUSFS_BRANCH="gki-android15-6.6"
GKI_DEFCONFIG="${KERNEL_ROOT}/arch/arm64/configs/gki_defconfig"

# --- 版本解析：单点逻辑在 resolve-versions.sh。
# CI 上由预览步骤先行解析并写入 KSU_REF_FINAL 等 env，此处直接信任（防两次
# 解析间上游漂移）；本地运行无该 env 时自行解析。已验证配对表也在该脚本里。
KSU_TAG="${KSU_TAG:-}"
KSU_COMMIT="${KSU_COMMIT:-}"
SUSFS_COMMIT="${SUSFS_COMMIT:-}"
if [ -z "${KSU_REF_FINAL:-}" ]; then
  mkdir -p "${ROOT}/out"
  bash "${ROOT}/scripts/resolve-versions.sh" --env-file "${ROOT}/out/resolve.env"
  # shellcheck source=/dev/null
  . "${ROOT}/out/resolve.env"
fi
ref="${KSU_REF_FINAL}"
echo "[+] resolve mode: ${KSU_RESOLVE_MODE:-env}"

# --- susfs checkout：HEAD 或解析出的 commit ---
git clone --depth=30 --branch "${SUSFS_BRANCH}" \
  https://github.com/ShirkNeko/susfs4ksu.git "${SUSFS_DIR}"
if [ "${SUSFS_REF_FINAL}" != "HEAD" ]; then
  git -C "${SUSFS_DIR}" fetch --depth=30 origin "${SUSFS_COMMIT_FINAL}"
  git -C "${SUSFS_DIR}" checkout -q --detach FETCH_HEAD
  echo "[+] susfs4ksu pinned @ $(git -C "${SUSFS_DIR}" rev-parse --short HEAD)"
else
  echo "[+] susfs4ksu HEAD @ $(git -C "${SUSFS_DIR}" rev-parse --short HEAD)"
fi

cd "${KERNEL_ROOT}"
if [ ! -d KernelSU ]; then
  if ! git clone --depth=1 --branch "${ref}" "${KSU_REPO}" KernelSU; then
    rm -rf KernelSU
    git clone --filter=blob:none "${KSU_REPO}" KernelSU
  fi
fi
git -C KernelSU fetch --depth=1 origin "${ref}"
git -C KernelSU checkout -q --detach FETCH_HEAD
# 本地重跑时清掉上次 10_/sed/手工改动，保证 patch 总是打在干净源上。
git -C KernelSU reset --hard -q HEAD
if [ -z "${KSU_TAG}" ]; then
  # 联动/commit 模式没有名字：恰为 tag 提交则用 tag 名，否则退回短 SHA。
  KSU_TAG="$(git -C KernelSU describe --tags --exact-match HEAD 2>/dev/null \
    || git -C KernelSU rev-parse --short HEAD)"
fi
ksu_persist_tag

# 10_：驱动侧 SUSFS。susfs4ksu 以官方 KSU 为基准维护，此处应当干净打上；
# 有 hunk 失败即中止（上游漂移需人工对齐，不要带病构建）。
cd "${KSU}"
patch -p1 --no-backup-if-mismatch \
  < "${SUSFS_DIR}/kernel_patches/KernelSU/10_enable_susfs_for_ksu.patch"

# 10_ 已知 bug（ShirkNeko/susfs4ksu#10 被关未合）：把 selinux_hide.c 里两个
# 运行时解析的函数指针改成 extern 函数，但使用点仍是裸 if (fn) 真值判断，
# GKI 树内 CONFIG_WERROR 下 -Wpointer-bool-conversion 必炸。显式与 NULL 比较。
sed -i \
  -e 's/if (security_dump_masked_av_fn)/if ((void *)security_dump_masked_av_fn != NULL)/' \
  -e 's/if (context_struct_compute_av_fn)/if ((void *)context_struct_compute_av_fn != NULL)/' \
  kernel/feature/selinux_hide.c

# --- KernelSU 版本号：在构建沙箱外算好并写进源码 ---
# kernel/Kbuild 用 `30000 + git rev-list --count HEAD` 现算版本；kleaf 在沙箱里
# 构建，KernelSU 的 .git 不可见，Kbuild 会落到 `-DKSU_VERSION=16`。内核随后通过
# KSU_IOCTL_GET_INFO 上报 16，所有按版本判断能力的工具（如 altdb 要求 >= 32525）
# 都会拒绝一个本来可用的内核。这里在进入构建沙箱前把真实版本写进 Kbuild。
# 即使这里算错，运行时能力仍由使用方的 DISABLE_ESCAPE ioctl 探测兜底。
git -C "${KSU}" fetch --unshallow --tags 2>/dev/null || true
KSU_COUNT="$(git -C "${KSU}" rev-list --count HEAD 2>/dev/null || echo 0)"
if [ "${KSU_COUNT}" -ge 2525 ]; then
  KSU_VER=$((30000 + KSU_COUNT))
else
  # 拿不到完整历史（离线/浅克隆）时的兜底：当前 main 的 30000+2716。
  # 只需 >= 32525 即可通过版本闸门，驱动的真实能力由运行时探测决定。
  KSU_VER="${KSU_VERSION_FALLBACK:-32716}"
  echo "[!] KernelSU git history unavailable (count=${KSU_COUNT}); pinning ${KSU_VER}" >&2
fi
if [ "${KSU_VER}" -lt 32525 ]; then
  echo "ERROR: KernelSU version ${KSU_VER} is below the supported minimum 32525" >&2
  exit 1
fi
sed -i \
  "s|KSU_VERSION=\$(shell expr 30000 + \$(KSU_GIT_VERSION))|KSU_VERSION=${KSU_VER}|" \
  "${KSU}/kernel/Kbuild"
sed -i "s|-DKSU_VERSION=16|-DKSU_VERSION=${KSU_VER}|" "${KSU}/kernel/Kbuild"
if grep -q -- '-DKSU_VERSION=16' "${KSU}/kernel/Kbuild"; then
  echo "ERROR: failed to pin KernelSU version; Kbuild fallback still present" >&2
  exit 1
fi
grep -q -- "-DKSU_VERSION=${KSU_VER}" "${KSU}/kernel/Kbuild" \
  || { echo "ERROR: pinned KernelSU version not found in Kbuild" >&2; exit 1; }
echo "[+] KernelSU version pinned: ${KSU_VER} (commits ${KSU_COUNT})"

cd "${KERNEL_ROOT}"

# 驱动挂进 GKI 树（与官方 setup.sh 同构：相对 symlink + Makefile 追加 + Kconfig endmenu 前）。
DRIVER_DIR="${KERNEL_ROOT}/drivers"
ln -sf "$(realpath --relative-to="${DRIVER_DIR}" "${KSU}/kernel")" "${DRIVER_DIR}/kernelsu"
grep -q "kernelsu" "${DRIVER_DIR}/Makefile" \
  || printf '\nobj-$(CONFIG_KSU) += kernelsu/\n' >> "${DRIVER_DIR}/Makefile"
grep -q 'source "drivers/kernelsu/Kconfig"' "${DRIVER_DIR}/Kconfig" \
  || sed -i '/endmenu/i\source "drivers/kernelsu/Kconfig"' "${DRIVER_DIR}/Kconfig"

ksu_rev="$(git -C KernelSU rev-parse --short HEAD)"
echo "[+] KernelSU integrated (${KSU_COMMIT:-${KSU_TAG}} @ ${ksu_rev})"

FRAGMENT="${ROOT}/configs/kernelsu.fragment"
while IFS= read -r line; do
  [[ -z "${line}" || "${line}" =~ ^# ]] && continue
  key="${line%%=*}"
  if grep -qE "^${key}=" "${GKI_DEFCONFIG}"; then
    sed -i "s|^${key}=.*|${line}|" "${GKI_DEFCONFIG}"
  elif grep -qE "^# ${key} is not set" "${GKI_DEFCONFIG}"; then
    sed -i "s|^# ${key} is not set|${line}|" "${GKI_DEFCONFIG}"
  else
    printf '\n%s\n' "${line}" >> "${GKI_DEFCONFIG}"
  fi
done < "${FRAGMENT}"

# 内核侧 SUSFS：fs/ 与 include/linux/ 直接覆盖，50_ 打 GKI 树。
cp -a "${SUSFS_DIR}/kernel_patches/fs/." "${KERNEL_ROOT}/fs/"
cp -a "${SUSFS_DIR}/kernel_patches/include/linux/." "${KERNEL_ROOT}/include/linux/"

cd "${KERNEL_ROOT}"
patch -p1 --forward --fuzz=3 \
  < "${SUSFS_DIR}/kernel_patches/50_add_susfs_in_gki-android15-6.6.patch"

# Droidspaces：SYSVIPC/IPC_NS/POSIX_MQUEUE 会给 task_struct 中段加
# sysvsem/sysvshm 字段、移动 KMI——release 串与官方一致时 vendor 模块照常
# 加载但 CRC 失配，直接 bootloop（二分 #56–#61 + Droidspaces-OSS 文档双重实证）。
# kABI 补丁把两字段挪进 ANDROID_KABI 预留位 6/7+8，布局不变。若本树 slot
# 不匹配，换 configs/ 里其余编号变体。
patch -p1 --forward --no-backup-if-mismatch \
  < "${ROOT}/configs/sysvipc-kabi-6_7_8.patch"

# 10_ Kconfig 菜单与 SukiSU builtin 同名同构（默认全 y）；显式写出防上游默认漂移。
# 取值对齐已验证的 builtin 配置（SUS_PATH=n、SUS_SU 无此键勿加）。
# 官方 Kconfig 无 KSU_MANUAL_SU / KSU_FEATURE_ADBROOT，不要写。
cat >> "${GKI_DEFCONFIG}" <<'EOF'

# === SUSFS (官方 KernelSU + 10_ Kconfig) ===
CONFIG_KSU_SUSFS=y
CONFIG_KSU_SUSFS_SUS_PATH=n
CONFIG_KSU_SUSFS_SUS_MOUNT=y
CONFIG_KSU_SUSFS_SUS_KSTAT=y
CONFIG_KSU_SUSFS_SPOOF_UNAME=y
CONFIG_KSU_SUSFS_ENABLE_LOG=y
CONFIG_KSU_SUSFS_HIDE_KSU_SUSFS_SYMBOLS=y
CONFIG_KSU_SUSFS_SPOOF_CMDLINE_OR_BOOTCONFIG=y
CONFIG_KSU_SUSFS_OPEN_REDIRECT=y
CONFIG_KSU_SUSFS_SUS_MAP=y
CONFIG_TMPFS_XATTR=y
CONFIG_TMPFS_POSIX_ACL=y
EOF
