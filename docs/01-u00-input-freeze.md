# U00 — 输入冻结与校验

日期：2026-12-09。依据 [立项报告 §4.5](00-project-proposal.md)。状态：**U00 PASS（首轮实际下载校验通过，源码 SHA256 已回填；锁定后自动复核另行记录）**。

## 冻结合同

- LINBIT drbd-utils 9.22.0：上游 [v9.22.0](https://github.com/LINBIT/drbd-utils/tree/409097fe02187f83790b88ac3e0d94f3c167adab)，tag 指向 commit `409097fe02187f83790b88ac3e0d94f3c167adab`。构建输入为 LINBIT 正式发布 tarball，而非 GitHub 自动生成的 tag 归档。SHA512 来自 Alpine APKBUILD；SHA256 已从通过 SHA512 校验的同一文件计算并回填锁文件。
- Alpine drbd-utils 9.22.0-r1：固定 [aports commit](https://github.com/alpinelinux/aports/tree/d1bfe4195d0a52990a4513afcc62e5be1fbafd94/main/drbd-utils)。四个参考文件均记录 Git blob；补丁与 initd 同时核对 APKBUILD 的 SHA512。许可声明 GPL-2.0-or-later，保留原始文件和上游许可证，OpenRC 脚本仅作参考。
- 立项报告的 GLOB_MAGCHAR 补丁 blob SHA 记录不完整。固定目录及文件 API 返回完整值 `7f1cf9416e8b76d832233e13c2dffa25c2e17e5d`；实际下载字节已通过 Git blob 与 SHA512 双重核验。原报告保留为历史底本。
- 官方 OpenWrt SDK：25.12.0 / kirkwood/generic / Linux x86_64 / GCC 14.3.0 / musl EABI，目标 arm_xscale（ARMv5TE soft-float）。文件名及 SHA256 来自[官方清单](https://downloads.openwrt.org/releases/25.12.0/targets/kirkwood/generic/sha256sums)。具体目标 ABI 仍需 U04 ELF 和 U07 实机验证。
- 官方 [version.buildinfo](https://downloads.openwrt.org/releases/25.12.0/targets/kirkwood/generic/version.buildinfo) 为 `r32713-f919e7899d`，而 [pogowrt-root 工作流](https://github.com/SiliCAT/pogowrt-root/blob/main/.github/workflows/build.yml) 固定 OpenWrt `4da53efc2fe744601e6189492dbd06b8930d72b8`（v25.12.0 tag 指向的 commit）。官方 SDK 与自建固件不可直接宣称同源或 ABI 完全相同。官方 SDK 仅用于 P01 用户空间先行验证，最终需在实际工具链复验。
- 官方 config.buildinfo、feeds.buildinfo、version.buildinfo 也已锁定发布 SHA256；官方 feeds 的五个固定提交与当前 pogowrt-root 工作流对应。U00 不更新或安装 feeds。

完整下载 URL 和校验值统一放在 [inputs/u00.lock](../inputs/u00.lock)。`-` 表示该类型摘要没有独立预期值，不表示已验证；每项至少有一种预期摘要。首轮 CI 已对全部九项输入的实际下载字节完成预期摘要校验；源码 SHA256 已由实际观察值回填。官方发布清单的签名未在本次会话独立验证。

## 执行

GitHub Actions：U00 - Verify frozen inputs，可手动运行；main 上 U00 输入或校验实现改变时自动复核。仅下载、校验、读取归档并查询 SDK 主机侧交叉编译器版本；不编译 DRBD、不应用补丁、不运行目标 ELF、不构建内核。

本地 amd64 Linux（bash、curl、git、coreutils、tar、zstd、file）：

    bash scripts/verify-u00.sh "$(mktemp -d /tmp/pogowrt-u00-evidence.XXXXXX)"

证据 Artifact 保存日志、冻结清单、观察到的 SHA256/SHA512、Git blob SHA、参考文件、发布元数据、源码文件清单及 SDK 工具链报告。大型 tarball/SDK 不上传，临时下载目录自动清理。失败时保留已取得的证据，不跳过校验，不自动改锁。

## U00 退出条件

- [x] 正式 tarball 的 SHA512 与 Alpine 声明一致；实际 SHA256 审核后回填 inputs/u00.lock。
- [x] APKBUILD、两个补丁、initd 的 Git blob 与固定来源一致；三个附属文件的 SHA512 一致。
- [x] SDK 与三份官方 buildinfo 的 SHA256 一致，SDK 可读取，交叉编译器实际目标及 GCC 版本符合合同。
- [x] 归档许可证路径和输入证据可复核；记录 CI run、Artifact、锁文件 commit；确认源 SHA256 已回填后再进入 U01。

若任意输入不匹配，停止并报告，不采用其他版本或修改预期值来消除错误。U01 原版构建探测、U02 补丁应用及封装均不属于本次。

## 首轮实测与收尾记录（2026-12-09）

- 验证代码与原锁 commit：[`4689e26ff436a0cc623aa874f89887d48638d218`](https://github.com/SiliCAT/pogowrt-drbd/commit/4689e26ff436a0cc623aa874f89887d48638d218)。
- [CI run #1](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48375523131)，job [verify](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48375523131/job/148559051943)，全部步骤 success；核心校验约 49 秒。
- [Evidence Artifact](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48375523131/artifacts/16320081856)：ID 16320081856，17 个文件，18112 bytes，GitHub 报告 SHA256 `774fcc8473994a96e8d41dbe53fc0913f7ec663f7953f33e8c050fecb0100e03`，有效期至 2027-03-09。审核依据为完整 job 日志及 Artifact 元数据，未独立解包 Artifact。
- 九项文件均匹配原锁的全部预期摘要；源码归档可列出文件且许可证路径筛选成功（脚本退出成功证明，未逐一审阅许可证全文）。
- SDK 解压成功，交叉编译器实际输出 GCC 14.3.0、target arm-openwrt-linux-muslgnueabi、r32713-f919e7899d；配置 `--with-cpu=xscale --with-float=soft`，线程模型 posix。未生成目标 ELF。

### 实际观察 SHA256（首轮日志）

| 文件 | SHA256 |
|---|---|
| `drbd-utils-9.22.0.tar.gz` | `75070ca305e82611df9e5f31af210700e93cf7802cbd25f4edad97d75373ed0b` |
| `APKBUILD` | `b0b6ac8290e524684f47a6399ccf1c82c0e029ef5ecd0376dbcf9eee6bc60fdf` |
| `drop_use_of_GLOB_MAGCHAR.patch` | `8ddaf7915f2f18f4a42cf74556583df6020b94629ebc04494339d4b7997fdfb8` |
| `drbdsetup-permissions.patch` | `c091d3e655aefefbd9f7e50621b008b862275968181ecc23353b884111c49330` |
| `drbd.initd` | `6b993d6fcf7a3adac478beebd524e801cd051d3c49744e335f910fd65c175481` |
| `openwrt-sdk-25.12.0-kirkwood-generic_gcc-14.3.0_musl_eabi.Linux-x86_64.tar.zst` | `af8db57c82792103f58ba7458d2891f661097c65a42896a7cd8dda6bbcde9c26` |
| `config.buildinfo` | `d9f6b4f4bb0a462a216f7458edeccd19f2b62907cbee4a2b16de56ce07e1e586` |
| `feeds.buildinfo` | `724449cc6d7e8cdff082c559b2de63fdb4f90149022d620635083bba78f55d77` |
| `version.buildinfo` | `6053dc021e127993a63447f321001d8420a54322829b5c240c827e77bfc169d3` |

源码 SHA256 已回填至本次收尾 commit 的 inputs/u00.lock；其余预期摘要保持原值。锁文件变更触发原有自动校验流程，不改变已审核的输入字节。新一轮复核结果未在本记录中预先宣告。

U00 输入冻结条件满足。下一阶段 U01 为未打补丁的原版构建探测；本次未进入 U01，不构建内核、不生成 APK、不运行目标程序。官方发布清单签名仍未独立验证，实际固件工具链复验及 ELF/实机验收留待既定后续阶段。
