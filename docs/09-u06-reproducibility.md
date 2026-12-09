# U06 — 可重复构建专项研究

日期：2026-12-09。状态：U06.01 源码初审完成；U06.02/03 A/B 原生基线实验已完成；U06.04 主要非确定性来源已定位；U06.05 C/D 实验 PASS；U06.06 正式配方收敛完成；U06.07 U03–U05 闭环回归 PASS；**U06 正式收尾。**U04/U05 已正式收尾。

## 01 已核实的非确定性机制

固定 [DRBD user/shared/drbd_buildtag.sh](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/user/shared/drbd_buildtag.sh)：若 WANT_DRBD_REPRODUCIBLE_BUILD 或 SOURCE_DATE_EPOCH 任一为空，嵌入 build by USER@HOSTNAME, 当前时间；否则为 reproducible build, 按 SOURCE_DATE_EPOCH 转换的 UTC 时间。原版 tarball 保留 GITHASH/GITDIFF；v9/v84 全部五程序链接 drbd_buildtag.o。故预计默认 ELF 会随时间/主机变化，尚未实测本轮。原版机制足以作为候选，无需先加源码补丁。

固定 OpenWrt SDK 源码：[include/package.mk#L18](https://github.com/openwrt/openwrt/blob/f919e7899d0b6b0edbdc8fdef02b79737b123f6c/include/package.mk#L18)、[include/package-pack.mk#L440-L442](https://github.com/openwrt/openwrt/blob/f919e7899d0b6b0edbdc8fdef02b79737b123f6c/include/package-pack.mk#L440-L442)、[scripts/get_source_date_epoch.sh](https://github.com/openwrt/openwrt/blob/f919e7899d0b6b0edbdc8fdef02b79737b123f6c/scripts/get_source_date_epoch.sh)。PKG_SOURCE_DATE_EPOCH 从 package 目录计算，优先 version.date，再 git/hg，最后脚本 mtime；SDK recipe 由外部复制，不应假定 epoch 直接等于源 release 时间。PACK 目标导出 PKG_SOURCE_DATE_EPOCH 和 SOURCE_DATE_EPOCH；实际编译环境是否继承需实证，且单独存在 SOURCE_DATE_EPOCH 并不会启用 DRBD 的双变量分支。[apk mkpkg](https://github.com/alpinelinux/apk-tools/blob/d093f7c198a64bff0cd58afeaf638909fda24ca8/src/app_mkpkg.c) 记录文件 hash、mtime、ACL、installed-size 等，时间元数据也需比较。

## 02–03 A/B 原生基线

两个独立 ubuntu-24.04 Runner，均使用原 U03 脚本、冻结 SDK/source/patch、原配方及原宿主工具准备；不设置上述两个变量，不修改原始构建过程。checkout 当前研究提交但检查 recipe/patch/输入锁/构建脚本与 U03 commit 无差异。记录宿主版本、身份、UTC 时间和外层环境（不代表 make 内部实际变量）。两个 job 分别下载校验输入、解压到独立随机临时目录、构建并归档，比较 job 仅使用 host apk，不再编译或执行 ARM。

对照固定 U04/U05 基线：从 inputs/u04-u05-accepted.lock.json 下载确切 Evidence ZIP，校验 API 元数据和 ZIP 摘要、五最终 ELF 与 inventory 摘要。对比 A/B 与基线的 APK SHA256（基线来自 U03 锁）、原始 ELF 记录 hash、实际最终 ELF hash/size、全部 payload 字节 hash、ADB JSON 的全部字段及 lifecycle 脚本。A/B APK 先 verify、检查路径白名单再解包；在临时目录内运行、不执行安装脚本。提取二进制内 buildtag 文本并展示；不把字符串差异直接当作唯一原因。记录实际 SDK config 及宿主工具差异，ADB 逐字段差异写入 JSON。

本轮是测量：不同摘要属于有效实验结果，不使观察工作流失败；输入错误、构建失败、无法取证则失败。只有 A/B APK 字节 hash 一致才称本轮 A/B 完全复现；基线是否一致另报；即便一致亦非跨工具链/时间/环境的普遍保证。若不同则 U06 未结项，需按差异定位。无自动替换正式候选包。

## 04 后续条件实验（未实施）

先根据 A/B 证据决定是否只在 recipe 编译环境设置 WANT_DRBD_REPRODUCIBLE_BUILD=1 与明确的固定 SOURCE_DATE_EPOCH（单独控制变量、核实 SDK epoch 选择与传递、必要时 package version.date），再次两个独立干净构建。优先使用上游已有机制；不为消除差异盲目修改源码。若 ELF 内容仍异，检查编译路径、生成代码、build-id、宿主工具版本；若仅 ADB 元数据不同，检查 mtime、build-time/identity、压缩和签名。任何实质性配方改变需重新做 U04/U05 静态准入。U07/U08 未启动。

## A/B 正式归档（2026-12-09）

[Run #1](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48397789778)，commit 8174ddc8c55b76f12b6c599fd8a1f4baa91d5108，三个 Job 均 success。A job 148638862684，B job 148638863160，compare job 148640115736。完整日志共 1721/1741/314 行；Artifact API 元数据已核对，审核者未另外独立解包 ZIP。

| 证据 | Artifact ID | ZIP SHA256 |
|---|---|---|
| A | [16332747009](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48397789778/artifacts/16332747009) | 00feb72975a5652ae9abf65ef52c57a5248a9042806cb05d377d2a9820c801fd |
| B | [16330997742](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48397789778/artifacts/16330997742) | c622c3d677094f3a6d1aae92f20f5a54d285b7b70b57471c049d8f942d776fe4 |
| Compare | [16333131809](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48397789778/artifacts/16333131809) | a2efa6a9860bfe8254edd7a2674d3c0826767d62dcd3a6bc8c74c9ddb5f02e0a |

A APK SHA256 a7c62ea20a24e5f0c1223e1ec45de97a19b62b21fcc1fa198cf342206c579b8c；B APK SHA256 afdcbbd4c06510be826f50422cdbf9eee5bb85b306c52a849ae61bb08c7ad31f。A/B 两次原生 compile 14.52/14.56 秒。Runner image 20261129.29.1、16 项记录宿主包、SDK .config 相同；两个 job 主机名均 runnervmdxvd2，用户 runner，外层两个环境变量均未设置。各自五最终 ELF 含 build by runner@runnervmdxvd2, 2026-12-09 20:28:09（A）及 20:28:34（B），相差25秒。独立 job 不代表已经验证不同主机名。

A↔B、基线↔A、基线↔B 均原始 ELF 5/5 不同、最终 ELF 5/5 不同、非 ELF 6/6 相同；ADB 恰好六字段不同（五 ELF hash 与 /info/hashes），其余可观察字段、mtime、ACL、大小、依赖、scripts 一致；APK 均不同。apk-tools mkpkg 的 unique id 由 ADB 内容 SHA256 计算（取对应长度），故包标识随 ELF hash 变化是正常结果。buildtag 为主要嫌疑，未逐字节证明唯一差异来源。基线实验 PASS，字节级复现尚未达标；不改封装层。

## U06.05 — C/D 原生可重复模式实验

采用 [OpenWrt Build/Compile/Default](https://github.com/openwrt/openwrt/blob/f919e7899d0b6b0edbdc8fdef02b79737b123f6c/include/package-defaults.mk#L127-L148) 的 MAKE_VARS 标准接口，仅追加：

    MAKE_VARS += \
        WANT_DRBD_REPRODUCIBLE_BUILD=1 \
        SOURCE_DATE_EPOCH="$(PKG_SOURCE_DATE_EPOCH)"

此次将上述四行增量保存为 experiments/u06-cd/recipe.patch，仅在 C/D 两个独立 CI checkout 中 git apply，compare checkout 同样应用以便校验实际 recipe；该文件是临时配方实验 overlay，并非 DRBD 源码兼容补丁，也不复制到 SDK 源码 patches。正式 package/drbd-utils/Makefile、PKG_RELEASE、U03 build script、源码补丁和历史验收锁保持不变，避免额外 U03 构建及未经验证替换候选包。A/B workflow 历史可从固定 commit 恢复，当前 U06 workflow 改为 C/D。

沿用 native PKG_SOURCE_DATE_EPOCH，暂不新增 version.date 或硬编码时间。编译日志中抓取实际注入的非空 epoch，并验证五个最终 ELF 的 buildtag 都精确等于该 epoch 对应 UTC 文本；C/D epoch、原始 ELF、11 文件、ADB、APK 分别报告是否一致。不同结果仍是有效实验，缺失变量或错误 buildtag 为实验设置错误。保留已验收历史基线并继续三组对照。若 C/D 成功，再提议将已验证增量正式纳入配方、处理发行版本及重新 U04/U05 静态验收；本轮不改变正式交付物。若 epoch 不同则再研究 native version.date；若原始 ELF 或 APK 不同则按差异定位。不执行目标程序。

## C/D 正式归档（2026-12-09）

[Run #2](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48399282424)，commit 65805dfb2ffe899c7cb965e70a57607944479394，C、D、compare 三 Job success。完整日志分别 1739、1761、321 行；两构建各 28 文件，比对 35 文件。所有证据 ID、ZIP SHA256、APK SHA256、五个原始/最终 ELF SHA256、epoch 与五项 result 冻结于 [inputs/u06-cd-repro.lock.json](../inputs/u06-cd-repro.lock.json)。

| 项目 | C | D |
|---|---|---|
| job | 148644195901 | 148644196263 |
| artifact | [16333128536](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48399282424/artifacts/16333128536) | [16332624015](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48399282424/artifacts/16332624015) |
| 主机名 | ip-10-0-134-14 | runnervmdxvd2 |
| 宿主 kernel | 7.0.0-1018-aws | 7.0.0-1020-azure |
| work | /tmp/tmp.l6ugNQ33ZO | /tmp/tmp.u4Bucj6Y6H |
| compile | 10.19s | 13.06s |
| C warning | 13 | 13 |

Runner image 20261129.29.1、16 项宿主包、SDK .config 相同，外层两变量未主动设置；实际 compile 命令显式 WANT_DRBD_REPRODUCIBLE_BUILD=1 SOURCE_DATE_EPOCH="1772496855"。五最终 ELF 全部为 reproducible build, 2026-03-03 00:14:15。该时间精确等于 OpenWrt [f919e789](https://github.com/openwrt/openwrt/commit/f919e7899d0b6b0edbdc8fdef02b79737b123f6c) committer date（author date 2026-02-25 23:02:11 UTC），未确定 SDK 内实际命中哪个取值分支；不新增 version.date。

C/D 五项结果全 true：epoch、五原始 ELF、11 payload、ADB 全字段及完整 APK 完全一致（SHA256）。与历史 r1 对比，五 ELF 不同、六非 ELF 相同，ADB 仅五文件 hash 与包标识不同。不同 Evidence ZIP 是正常现象。Compare [artifact 16333283205](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48399282424/artifacts/16333283205) 677394 bytes，35 文件。CI 已实际校验、解包，审核者依据完整日志及 API 元数据，未另行下载解包。U06.05 PASS；仅对固定 SDK 及当前实验环境得出结论，不外推未来自建工具链。

## U06.06–07 正式配方收敛与闭环回归

将实验增量四行原样纳入正式 package/drbd-utils/Makefile，保留 PKG_RELEASE=1（历史 r1 仅内部候选、未发布，便于证明正式构建与 C/D 指纹一致；未来正式发布后按版本递增原则处理）。不改原源码、两补丁、原 U03 构建脚本或持久化合同。历史两个验收锁不覆盖，C/D 锁为新回归的期望指纹而非正式准入记录。

U03 push 工作流由 package -> audit 两独立 job 构成：一次正式原生构建，必须匹配固定 C/D APK SHA256；成功后使用上传步骤的 artifact ID/digest、当前 run/attempt/commit 精确绑定，校验 API 元数据及实际 ZIP SHA256，生成 evidence/source-lock.json（来源为本轮，不修改仓库锁）。audit 仅下载冻结 SDK 宿主工具；原审核器接受可选锁路径，保留 U04/U05 全部原合同，额外校验编译 epoch、五原始及最终 ELF 指纹与五 buildtag。任一不符即失败，不能以观察实验的绿灯代替准入。独立上传回归 Evidence。既有 U04/U05 工作流改为手动历史重放，checkout 固定 ed14a14（旧配方与旧锁一致），不因新审核器自动重跑旧包；U06 双构建工作流改手动，验证正式 recipe 与 C/D 增量完全一致，不再重复叠加。实验 patch 保留为历史设计及验证依据，不进源码补丁目录。

U06.07 尚待本轮回归日志；只有正式 package 与 audit 都通过，才冻结新版正式候选并收尾 U06。当前 SHA gate 只针对冻结基线，未来输入或配方变更需显式重新研究并更新期望合同；不自动接受新 hash。U07/U08 未启动，不执行安装或 ARM 程序。

## U06.07 正式闭环回归与 U06 结项（2026-12-09）

[U03 Run #3](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48401094988)，commit 7c364d3fe13bd004e81368814dda633b5b987d06，attempt 1。package job 148650707416（1740 行），audit job 148652120047（713 行），全部步骤 success。package compile 15.36s，原有13条 C warning，无新增 C warning；stage=complete / exit_code=0。正式 recipe 与 C/D 实验增量一致，未变 PKG_RELEASE=1。

- R01–R09 全 PASS：正式构建、C/D APK SHA256 gate、独立 Artifact 来源及 ZIP 校验、epoch、五原始 ELF 指纹、五最终 ELF 指纹、五 buildtag、完整 U04/U05 原合同。
- C/D/E 三独立构建 APK SHA256 均为 43a1f225d3be21ac9d326104187ea34da39178ad8d5521195eb778fdbbddaaa9；原始及最终五 ELF SHA256 一致。正式产物 APK 316444 bytes，Payload 696437 bytes，五 ELF 677821 bytes，业务 696041 bytes。历史 APK 316522 bytes，仅压缩体积减少78 bytes；每个最终 ELF 大小未变。
- 原始 ELF v5TE、EABI5 soft-float、musl interpreter、NEEDED、RELRO/NOW 等通过；最终 CPU attribute 仍因 strip 不可观察，U07 执行验证未做。
- 11 个普通文件及 ACL、mode、hash、conffiles、三个标准脚本全部通过，无额外文件、特殊权限、trigger；未执行安装脚本或 ARM 程序。

| Evidence | Artifact | ZIP SHA256 |
|---|---|---|
| package | [16331863875](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48401094988/artifacts/16331863875)，26 文件，401935 bytes | db083b156813c0c71a3416b155214d3313046e0417d0e844d497c56b2ba79c03 |
| audit | [16334460972](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48401094988/artifacts/16334460972)，48 文件，350370 bytes | 70e5510f7125a9797b2c8dd0ccca1ceb36b0ea810a17b9d4a87c3f849134dcf0 |

审核依据为两份完整日志和 API 元数据；CI 已实际下载校验并解包本轮 APK，审核者未另行独立解包 Evidence ZIP。正式候选锁为 [inputs/u06-accepted.lock.json](../inputs/u06-accepted.lock.json)，取代历史默认模式 r1 作为后续 U07/U08 的候选输入；旧两个历史锁及 C/D 实验锁原样保留。Artifact 到期 2027-03-09，需在此前下载留存，或以冻结配方重建并验证已知摘要。当前不发布正式生产包。

**U06.01–07 全 PASS，U06 结项。** 可重复结论限于当前冻结官方 SDK 和配方；未来自建工具链及其他版本独立复验。P01 尚未结项：按 [立项报告 4.5/5](00-project-proposal.md) 先做 U07 五 ELF 非破坏性 ARMv5 实机执行，U08 隔离配置解析及 dry-run，U09 总体验收，再正式进入 P02 Linux 原生内核模块封装。P02 可预先做只读源码、目标 kernel ABI、依赖及构建入口调查，但本次收尾不启动内核构建或更改 pogowrt-root。不得加载模块、操作生产块设备或假报复制功能通过。
