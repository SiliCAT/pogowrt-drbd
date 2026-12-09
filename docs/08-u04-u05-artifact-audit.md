# U04–U05 — 独立产物审核合同

日期：2026-12-09。状态：**U04、U05 PASS，正式收尾（静态产物合同）。** U02.05/U03 已收尾。

- 固定 inputs/u03-artifact.lock.json：U03 Run #2、attempt 1、commit、Artifact ID、ZIP SHA256、APK SHA256、五原始 ELF SHA256。CI 验证来源运行及 Artifact 元数据，下载原始 ZIP 并校验摘要；不会自动取最新 APK。复用已构建产物，只下载冻结 SDK 使用 host apk/readelf，不运行 make 或 ARM 程序。
- [OpenWrt apk 3.0.2 recipe](https://github.com/openwrt/openwrt/blob/f919e7899d0b6b0edbdc8fdef02b79737b123f6c/package/system/apk/Makefile) 固定 apk-tools d093f7c198a64bff0cd58afeaf638909fda24ca8；APK v3 ADB，不按 tar.gz 解释。已查 [adbdump](https://github.com/alpinelinux/apk-tools/blob/d093f7c198a64bff0cd58afeaf638909fda24ca8/src/app_adbdump.c)、[extract](https://github.com/alpinelinux/apk-tools/blob/d093f7c198a64bff0cd58afeaf638909fda24ca8/src/app_extract.c)、[ADB schema](https://github.com/alpinelinux/apk-tools/blob/d093f7c198a64bff0cd58afeaf638909fda24ca8/src/apk_adb.c) 及 JSON serializer（mode 为十进制整数）；从归档 ACL 读 root:root 和权限，非 root 解包所有权不作为证据。仅对冻结 SHA256 的本地候选包使用 allow-untrusted 进行内容校验/解包，不表示签名信任或生产仓库准入。
- U04.01：独立复核原始 readelf/file/hash 文本及固定摘要（原始 ELF 本身未保存在 U03 Artifact）。U04.02：从 APK 提取五 ELF，检查 ELF32、ARM、little-endian、EABI5 soft-float、musl interpreter、两个 NEEDED、无 RPATH/RUNPATH/TEXTREL，GNU_STACK RW、RELRO/NOW。若 SDK sstrip 移除属性节，记录最终 CPU attribute 不可观察，不将其伪造为 v5TE PASS；原始证据和 U07 实机共同补足。记录原始/最终 SHA256，最终 ELF 不要求与 strip 前字节相同。
- U05.01：ADB info 的包名、版本、arch、license、depends/provides；无触发器。依赖闭包由 U03 实测 libc -> libgcc1 支撑，实际目标解析另验。
- U05.02/03：严格 8 业务文件及 3 框架元数据文件；目录仅白名单祖先，归档 ACL root:root，ELF 0755、配置/许可证/元数据 0644，无链接/设备节点/特殊权限/xattrs。非 root 独立目录提取，复核实际文件及内容 hash、mode、size。不运行脚本。
- U05.04：两个配置精确匹配 recipe，framework list、conffiles、conffiles_static SHA256；升级保留行为不由静态审核证明。
- U05.05：[package-pack.mk](https://github.com/openwrt/openwrt/blob/f919e7899d0b6b0edbdc8fdef02b79737b123f6c/include/package-pack.mk#L522-L553) 三个标准生命周期脚本逐行与生成模板比对，不允许自定义命令或额外脚本。default_postinst 依文件列表条件操作，白名单无 init.d/modules.d/sysctl.d/uci-defaults 等。不是实际安装行为测试。
- U05.06：记录 APK 实际压缩字节数、ADB installed-size、普通文件逻辑大小、每 ELF 大小与摘要；不混淆 Artifact ZIP 和 APK，不将逻辑大小当作实际 XFS 分配空间。

固定 Artifact 到期后需明确更换输入并重新审核。

## 正式验收（2026-12-09）

[Run #1](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48395391053)，job 148630283408，commit ed14a14326c822c7fb096b0ed144e23e89f524e2，所有步骤成功。[Evidence](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48395391053/artifacts/16329139792) 48 文件、350637 bytes、ZIP SHA256 42a772117440569d3f24e9d088b75ffe88e405eeb5dce99e60024fa614a548cd。完整 653 行日志与 Artifact 元数据已审核；CI 实际验证/解包原始 ZIP 与 APK，本轮 Evidence ZIP 未由审核者再次独立解包。

- 来源元数据、ZIP/APK SHA256、两个输入锁、recipe、两个配置、两个补丁一致。
- U04.01 原始五 ELF 记录及 v5TE 属性通过；U04.02 五个最终 ELF 的 ELF32 ARM LE EABI5 soft-float、musl interpreter、libc.so/libgcc_s.so.1、GNU_STACK RW、RELRO/NOW、无 RPATH/RUNPATH/TEXTREL 通过。最终五 ELF 的 CPU attribute 均不可观察（strip 后）；不声称最终指令已实机验证。EXEC 非 PIE 保持基线。
- U05.01 name/version/arch/license/depends/provides 符合合同，无 triggers；U05.02/03 恰好 8 业务+3 框架普通文件，全部 root:root，ELF 0755，其余 0644，归档目录 0755；无特殊权限、链接、设备、xattrs、额外文件。11 文件逐一验证内容 hash、size、mode。
- U05.04 两配置与 recipe 一致，filelist/conffiles/conffiles_static SHA256/GPL 通过。U05.05 post-install/post-upgrade/pre-deinstall 与固定模板逐行一致，无额外脚本。未执行安装、升级或脚本。
- U05.06 APK 316522 bytes，ADB installed-size=payload 696437 bytes，业务 696041 bytes，五 ELF 677821 bytes。逻辑大小不是实际磁盘分配或 RSS。

最终 ELF 路径、字节数及 SHA256、审核来源和体积冻结于 [inputs/u04-u05-accepted.lock.json](../inputs/u04-u05-accepted.lock.json)。至此静态验收合同完成，原有 APK 仍为候选基线；U06 复现性、U07 实机安装/执行、U08 配置解析、生产签名与升级/持久化及自建工具链验证仍待进行。
