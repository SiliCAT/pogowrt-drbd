# U02.01–U02.03 — 单补丁兼容性探测

日期：2026-12-09。状态：U01 已收尾；U02.01–02 实验机制已提交，实际应用/构建和 U02.03 审核待 CI。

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
