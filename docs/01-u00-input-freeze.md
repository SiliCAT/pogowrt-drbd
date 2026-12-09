# U00 — 输入冻结与校验

日期：2026-12-09。依据 [立项报告 §4.5](00-project-proposal.md)。状态：已确定参考输入，等待归档字节校验与证据审核，**不是 PASS**。

## 冻结合同

- LINBIT drbd-utils 9.22.0：上游 [v9.22.0](https://github.com/LINBIT/drbd-utils/tree/409097fe02187f83790b88ac3e0d94f3c167adab)，tag 指向 commit `409097fe02187f83790b88ac3e0d94f3c167adab`。构建输入为 LINBIT 正式发布 tarball，而非 GitHub 自动生成的 tag 归档。SHA512 来自 Alpine APKBUILD；SHA256 必须从验证后的同一文件计算并回填锁文件。
- Alpine drbd-utils 9.22.0-r1：固定 [aports commit](https://github.com/alpinelinux/aports/tree/d1bfe4195d0a52990a4513afcc62e5be1fbafd94/main/drbd-utils)。四个参考文件均记录 Git blob；补丁与 initd 同时核对 APKBUILD 的 SHA512。许可声明 GPL-2.0-or-later，保留原始文件和上游许可证，OpenRC 脚本仅作参考。
- 立项报告的 GLOB_MAGCHAR 补丁 blob SHA 记录不完整。固定目录及文件 API 返回完整值 `7f1cf9416e8b76d832233e13c2dffa25c2e17e5d`；本次以此为候选锁值，仍须对实际下载字节核验。原报告保留为历史底本。
- 官方 OpenWrt SDK：25.12.0 / kirkwood/generic / Linux x86_64 / GCC 14.3.0 / musl EABI，目标 arm_xscale（ARMv5TE soft-float）。文件名及 SHA256 来自[官方清单](https://downloads.openwrt.org/releases/25.12.0/targets/kirkwood/generic/sha256sums)。具体目标 ABI 仍需 U04 ELF 和 U07 实机验证。
- 官方 [version.buildinfo](https://downloads.openwrt.org/releases/25.12.0/targets/kirkwood/generic/version.buildinfo) 为 `r32713-f919e7899d`，而 [pogowrt-root 工作流](https://github.com/SiliCAT/pogowrt-root/blob/main/.github/workflows/build.yml) 固定 OpenWrt `4da53efc2fe744601e6189492dbd06b8930d72b8`（v25.12.0 tag 指向的 commit）。官方 SDK 与自建固件不可直接宣称同源或 ABI 完全相同。官方 SDK 仅用于 P01 用户空间先行验证，最终需在实际工具链复验。
- 官方 config.buildinfo、feeds.buildinfo、version.buildinfo 也已锁定发布 SHA256；官方 feeds 的五个固定提交与当前 pogowrt-root 工作流对应。U00 不更新或安装 feeds。

完整下载 URL 和校验值统一放在 [inputs/u00.lock](../inputs/u00.lock)。`-` 表示该类型摘要没有独立预期值，不表示已验证；每项至少有一种预期摘要。当前所有归档哈希为来源声明值，尚未以实际下载字节复核。官方发布清单的签名未在本次会话独立验证。

## 执行

GitHub Actions：U00 - Verify frozen inputs，可手动运行；main 上 U00 输入或校验实现改变时自动复核。仅下载、校验、读取归档并查询 SDK 主机侧交叉编译器版本；不编译 DRBD、不应用补丁、不运行目标 ELF、不构建内核。

本地 amd64 Linux（bash、curl、git、coreutils、tar、zstd、file）：

    bash scripts/verify-u00.sh "$(mktemp -d /tmp/pogowrt-u00-evidence.XXXXXX)"

证据 Artifact 保存日志、冻结清单、观察到的 SHA256/SHA512、Git blob SHA、参考文件、发布元数据、源码文件清单及 SDK 工具链报告。大型 tarball/SDK 不上传，临时下载目录自动清理。失败时保留已取得的证据，不跳过校验，不自动改锁。

## U00 退出条件

- [ ] 正式 tarball 的 SHA512 与 Alpine 声明一致；实际 SHA256 审核后回填 inputs/u00.lock。
- [ ] APKBUILD、两个补丁、initd 的 Git blob 与固定来源一致；三个附属文件的 SHA512 一致。
- [ ] SDK 与三份官方 buildinfo 的 SHA256 一致，SDK 可读取，交叉编译器实际目标及 GCC 版本符合合同。
- [ ] 归档许可证路径和输入证据可复核；记录 CI run、Artifact、锁文件 commit；确认源 SHA256 已回填后再进入 U01。

若任意输入不匹配，停止并报告，不采用其他版本或修改预期值来消除错误。U01 原版构建探测、U02 补丁应用及封装均不属于本次。
