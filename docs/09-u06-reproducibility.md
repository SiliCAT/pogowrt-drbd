# U06 — 可重复构建专项研究

日期：2026-12-09。状态：U06.01 源码初审完成；U06.02/03 A/B 原生基线实验待 CI。U04/U05 已正式收尾。

## 01 已核实的非确定性机制

固定 [DRBD user/shared/drbd_buildtag.sh](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/user/shared/drbd_buildtag.sh)：若 WANT_DRBD_REPRODUCIBLE_BUILD 或 SOURCE_DATE_EPOCH 任一为空，嵌入 build by USER@HOSTNAME, 当前时间；否则为 reproducible build, 按 SOURCE_DATE_EPOCH 转换的 UTC 时间。原版 tarball 保留 GITHASH/GITDIFF；v9/v84 全部五程序链接 drbd_buildtag.o。故预计默认 ELF 会随时间/主机变化，尚未实测本轮。原版机制足以作为候选，无需先加源码补丁。

固定 OpenWrt SDK 源码：[include/package.mk#L18](https://github.com/openwrt/openwrt/blob/f919e7899d0b6b0edbdc8fdef02b79737b123f6c/include/package.mk#L18)、[include/package-pack.mk#L440-L442](https://github.com/openwrt/openwrt/blob/f919e7899d0b6b0edbdc8fdef02b79737b123f6c/include/package-pack.mk#L440-L442)、[scripts/get_source_date_epoch.sh](https://github.com/openwrt/openwrt/blob/f919e7899d0b6b0edbdc8fdef02b79737b123f6c/scripts/get_source_date_epoch.sh)。PKG_SOURCE_DATE_EPOCH 从 package 目录计算，优先 version.date，再 git/hg，最后脚本 mtime；SDK recipe 由外部复制，不应假定 epoch 直接等于源 release 时间。PACK 目标导出 PKG_SOURCE_DATE_EPOCH 和 SOURCE_DATE_EPOCH；实际编译环境是否继承需实证，且单独存在 SOURCE_DATE_EPOCH 并不会启用 DRBD 的双变量分支。[apk mkpkg](https://github.com/alpinelinux/apk-tools/blob/d093f7c198a64bff0cd58afeaf638909fda24ca8/src/app_mkpkg.c) 记录文件 hash、mtime、ACL、installed-size 等，时间元数据也需比较。

## 02–03 A/B 原生基线

两个独立 ubuntu-24.04 Runner，均使用原 U03 脚本、冻结 SDK/source/patch、原配方及原宿主工具准备；不设置上述两个变量，不修改原始构建过程。checkout 当前研究提交但检查 recipe/patch/输入锁/构建脚本与 U03 commit 无差异。记录宿主版本、身份、UTC 时间和外层环境（不代表 make 内部实际变量）。两个 job 分别下载校验输入、解压到独立随机临时目录、构建并归档，比较 job 仅使用 host apk，不再编译或执行 ARM。

对照固定 U04/U05 基线：从 inputs/u04-u05-accepted.lock.json 下载确切 Evidence ZIP，校验 API 元数据和 ZIP 摘要、五最终 ELF 与 inventory 摘要。对比 A/B 与基线的 APK SHA256（基线来自 U03 锁）、原始 ELF 记录 hash、实际最终 ELF hash/size、全部 payload 字节 hash、ADB JSON 的全部字段及 lifecycle 脚本。A/B APK 先 verify、检查路径白名单再解包；在临时目录内运行、不执行安装脚本。提取二进制内 buildtag 文本并展示；不把字符串差异直接当作唯一原因。记录实际 SDK config 及宿主工具差异，ADB 逐字段差异写入 JSON。

本轮是测量：不同摘要属于有效实验结果，不使观察工作流失败；输入错误、构建失败、无法取证则失败。只有 A/B APK 字节 hash 一致才称本轮 A/B 完全复现；基线是否一致另报；即便一致亦非跨工具链/时间/环境的普遍保证。若不同则 U06 未结项，需按差异定位。无自动替换正式候选包。

## 04 后续条件实验（未实施）

先根据 A/B 证据决定是否只在 recipe 编译环境设置 WANT_DRBD_REPRODUCIBLE_BUILD=1 与明确的固定 SOURCE_DATE_EPOCH（单独控制变量、核实 SDK epoch 选择与传递、必要时 package version.date），再次两个独立干净构建。优先使用上游已有机制；不为消除差异盲目修改源码。若 ELF 内容仍异，检查编译路径、生成代码、build-id、宿主工具版本；若仅 ADB 元数据不同，检查 mtime、build-time/identity、压缩和签名。任何实质性配方改变需重新做 U04/U05 静态准入。U07/U08 未启动。
