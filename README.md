# REDMI K90 (annibale) GKI + 官方 KernelSU + SUSFS

**完整复现说明（以这份为准）：[`BUILD-K90-GKI.md`](BUILD-K90-GKI.md)**

构建走 GitHub Actions。不要把 `gki/` / `out/` / `third_party/` 提交进仓库。

当前产物（`KSU_TAG` 为解析出的 KernelSU 版本或短 SHA）：

- 临时启动：`out/aosp-release/boot.img`（未压缩 Image；`boot-lz4.img` 在这台机上不能 `fastboot boot`）
- AnyKernel3：`out/KernelSU-<KSU_TAG>-annibale-aosp-6.6.77-4k-SUSFS-REL-AnyKernel3.zip`

内核：`6.6.77-android15-8-4k`（AOSP r15 + 内置官方 KernelSU + SUSFS + Droidspaces 容器配置 + `RFKILL=y`）。

不要用网上通用 GKI，会闪屏。不要用小米 OSS 当主构建。不要刷 16K。不要刷 `system_dlkm*.img`。
