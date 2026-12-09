# U02.01–U02.03 — 单补丁兼容性探测

日期：2026-12-09。状态：U02.01 PASS；U02.02 单补丁实验完成（原错误消除，完整构建 FAIL）；**U02.03 PASS（双补丁完整构建成功）**。

## 目标及变量控制

A 组为 [U01 run #1](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48377184041)（原版源码，v9 parser 因 gl_flags/GLOB_MAGCHAR 编译失败）。B 组仅增加 U00 冻结的 Alpine 原始补丁 [001-drop_use_of_GLOB_MAGCHAR.patch](../patches/001-drop_use_of_GLOB_MAGCHAR.patch)；不重写补丁，不引入 permissions 补丁，不扩展到 v84，不改变源码归档、SDK、编译器、CFLAGS、configure 参数、串行 make tools 或安装边界。

保留 U01 脚本及工作流不变。U02 独立脚本以 U01 为底本复制，只增补补丁校验和应用步骤及必要标签；两个独立 CI 流程保留明确的历史实验入口，避免污染原版基线。Runner 镜像及 APT 依赖实际版本由 CI 记录，尚非严格冻结；比较日志时需核对宿主版本差异。

## U02.01 — 原始补丁准入

来源：[Alpine 3.17 参考目录固定 commit](https://github.com/alpinelinux/aports/blob/d1bfe4195d0a52990a4513afcc62e5be1fbafd94/main/drbd-utils/drop_use_of_GLOB_MAGCHAR.patch)，上游 [33d5e8f7066116bd0a706c7cdda4950895164d34](https://github.com/LINBIT/drbd-utils/commit/33d5e8f7066116bd0a706c7cdda4950895164d34)。保留原作者、提交说明和内容，SHA512/Git blob 以现有 inputs/u00.lock 为唯一预期值。

在独立正式源码解压目录，先验证摘要，检查 git apply --numstat 仅为 v9 parser +20/-15，再 git apply --check --verbose、git apply --verbose、git apply --reverse --check --verbose。Git apply 不使用 fuzz；上下文精确匹配时允许行号偏移并记录。若已应用、校验失败或上下文不符则终止，禁止强行修补。保存补丁原文、前后 SHA256 和实际源码 diff。补丁应用步骤位于原 U01 smoke test 后、configure 前。

## U02.02 — 单补丁构建

沿用 U01 全套环境与 make -j1 tools。对照 U01 核实最小程序、configure、v9 scanner、v9 parser 和后续链接；首次失败停止，不追加任何补丁。五个目标程序仍为 v9 drbdadm/drbdsetup/drbdmeta、v84 drbdadm-84/drbdsetup-84；仅记录 file 和 SHA256，不交付二进制、不做 U04/U07 验收。

## U02.03 — 日志审核合同

| 判定项 | 条件 |
|---|---|
| U02.01 | 原补丁摘要和内容范围匹配、严格检查及实际应用通过 |
| U02.02 | 同条件下取得构建结果；确认是否越过 U01 的 parser 编译错误 |
| U02.03 | 比较 A/B 实际日志、宿主版本、阶段和首个错误，确认五个程序生成情况；未知缺陷另立最小修订实验 |

若 B 组构建失败，区分原错误是否消除及新增阻塞点；不提前宣布整个 U02/P01 PASS。若 B 组构建成功，仍需 U02.04 权限审核、U02.05 OpenWrt package Makefile、后续正式构建和实机验收。

## 执行与证据

GitHub Actions：U02 - Probe single musl patch；手动触发或 main 上对应脚本、工作流、补丁、锁文件变更自动触发。原版 U01 不因本次新增文件而触发。

    bash scripts/probe-u02.sh "$(mktemp -d /tmp/pogowrt-u02-evidence.XXXXXX)"

Artifact 在成功/失败均上传，除 U01 原有证据外增加 patch-verification.log、patch-apply.log、原补丁文件、applied-source.diff。未执行 make install、权限修订、APK 封装、目标程序或内核操作。

## B 组实测审核（2026-12-09）

- [Run #1](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48380255119)，commit 995bda2：脚本语法错误，未执行 DRBD 探测，排除为无效实验。
- [Run #2](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48380344277)，commit [00ea60a](https://github.com/SiliCAT/pogowrt-drbd/commit/00ea60aed22d1506366f15ebd1615da9bb4d0791)：有效 B 组，stage=make-tools，exit_code=2。
- [Artifact](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48380344277/artifacts/16324500793)：25 文件，45300 bytes，SHA256 ece3dff8d6b90dd3dcdb622d7750eb7ff30820adde98cdeb8a5efa3a7ed971ec。依据完整 Job 日志和 Artifact 元数据；未独立解包。
- 九项宿主包实际版本、runner 镜像、源码/SDK 摘要与 U01 一致；smoke、configure、shared、scanner、parser、postparse 均通过。001 三个 hunk 均为 -19 行偏移，精确上下文应用及反向检查通过。
- U01 gl_flags/GLOB_MAGCHAR 错误消失。新的首个阻塞为 user/v9/drbdadm_main.c:1267/1271/1292/1293/1294 的 off64_t 未定义；SCNd64 格式警告为伴随诊断，待 C 组复核。后续 v9、v84 未到达。
- Alpine 参考 musl 1.2.3 与官方 SDK 源码基线 musl 1.2.5 存在版本差异；源码已定义 _FILE_OFFSET_BITS=64。LINBIT 上游 [3fe463bd](https://github.com/LINBIT/drbd-utils/commit/3fe463bd165e2839cf3e261675c92477f8e60b37) 提供对应五处 off64_t → off_t 修订，见下文 C 组。不是 ARMv5 或 GCC 指令架构问题。

## U02.03 — C 组：增加且仅增加第二份上游补丁

B 组可通过原 commit 00ea60a 重现；当前脚本仍支持 single（默认本地参数），CI 手动选择 single。自动 push 和手动默认选 double。复用同一脚本和 workflow，避免复制构建代码与实验漂移。

002 [replace-off64_t-with-off_t](../patches/002-replace-off64_t-with-off_t.patch) 源自 LINBIT commit `3fe463bd165e2839cf3e261675c92477f8e60b37`（Khem Raj，2022-12-22），仅 user/v9/drbdadm_main.c +5/-5。GitHub connector 不支持直接下载 commit .patch，因此使用固定 commit API 的完整 unified diff hunk，保留作者、日期、提交消息和 Signed-off-by，以标准 patch header 封装。不是声称 GitHub .patch 下载字节相同；实际 hunks 未改动。本地计算冻结 SHA256/Git blob，见 [inputs/u02-patches.lock](../inputs/u02-patches.lock)，不改 U00 锁。

C 组在原有 001 应用后，增加独立 off_t 编译期控制检查：按原文件相同 feature macros 确认 signed 64-bit off_t、与 int64_t 兼容、SCNd64 格式通过 -Werror=format（仅用于独立 probe，不改 DRBD 编译参数）。只编译对象，不运行目标。再校验 002 SHA256/Git blob、限定 +5/-5 单文件、严格正向/反向应用、记录前后 SHA256 及实际 diff；之后完全复用原 configure 和 make -j1 tools。若失败即停，记录新阻塞；若五个目标均生成，再审核 U02.03。

    bash scripts/probe-u02.sh "$(mktemp -d /tmp/pogowrt-u02c-evidence.XXXXXX)" double

新增证据 variant.txt、offt-smoke.c/log、u02-patches.lock、002 原文、patch-002-verification.log、patch-002-apply.log、applied-source-002.diff。U02.04 权限修订、U02.05 封装、U03/U04/U07 均不在本次范围。

## C 组正式验收（2026-12-09）

- [Run #3](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48382018191)，commit [e05cfd4](https://github.com/SiliCAT/pogowrt-drbd/commit/e05cfd41eaaf01903c52d2f3ca6904f516f5577a)，variant=double，stage=complete，exit_code=0。
- [Artifact](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48382018191/artifacts/16324447900)：33 文件，52102 bytes，SHA256 2c2bc4442cd915fa55c88dab9af076d35a03fe007529fea47730dc36076c04e9。完整 Job 日志与 Artifact 元数据审核，未独立解包。
- 001/002 摘要、正反向应用检查通过；001 前后源码哈希与 B 组一致。64-bit signed off_t、int64_t 类型及 SCNd64 格式控制实验 PASS。九项宿主依赖与 B 组一致，runner 镜像相同。
- make -j1 tools 耗时约 9.8 秒；v9 drbdadm/drbdsetup/drbdmeta、v84 drbdadm-84/drbdsetup-84 五项均完成链接并通过存在性、非空、可执行检查；无新增编译阻塞。此前 off64_t 和格式错误消失。
- C 警告 13 条（v9 7/v84 6）：12 条 -Waddress（数组地址判断），1 条 -Wmaybe-uninitialized（v9 drbdsetup timeout_parms.timeout_type）。保留原始日志，不为了消除警告扩大补丁范围；后续应独立审核行为，尤其 v84 资源和 backing_dev 判断、v9 超时解析。
- 冻结 001、002 两份必要编译兼容补丁（+25/-20，两个 v9 源文件），无自行设计兼容修订。U02.01–03 PASS。此为直接编译探测，不代替 U03/U04/U07。下一阶段：[U02.04 权限审核](04-u02-install-permissions.md)。
