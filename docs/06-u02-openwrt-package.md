# U02.05 — OpenWrt 原生软件包设计

日期：2026-12-09。状态：**U02.05 PASS，正式收尾。** 配方经 U03 原生 SDK 构建验证；U04/U05 交付物审核独立进行。

## 01 程序调用与路径

固定 LINBIT 409097fe02187f83790b88ac3e0d94f3c167adab：[v9 drbdadm_linux.c](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/user/v9/drbdadm_linux.c)、[v9 drbdtool_common.c](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/user/v9/drbdtool_common.c)、[v9 drbdsetup.c](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/user/v9/drbdsetup.c)、[v84 drbdadm_main.c](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/user/v84/drbdadm_main.c)、[shared drbdmeta.c](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/user/shared/drbdmeta.c)。

| Path | Contract |
|---|---|
| /sbin/drbdadm | v9 通用入口、配置解析与版本分派 |
| /sbin/drbdsetup | v9 通用 Netlink 入口，8.4 分派 |
| /sbin/drbdmeta | 共享元数据工具，会调用 drbdsetup dstate |
| /lib/drbd/drbdadm-84 | 8.4 专用后端，调用 drbdsetup-84 及 drbdmeta |
| /lib/drbd/drbdsetup-84 | 8.4 专用 Netlink 后端 |

同目录查找 + PATH fallback，add_lib_drbd_to_path 使用 /lib/drbd；保持传统目录及标准 root PATH 包含 /sbin。最终分派行为 P03 实测，不能以源码代替运行验证。

## 02 配置准入

保留 /etc/drbd.conf 两条相对 include（上游模板），/etc/drbd.d/global_common.conf 改为最小 global { usage-count no; }；v9/v84 均支持 usage-count no，空 *.res glob 的解析逻辑允许无匹配。两份文件均声明 conffiles，未交付任何 resource、handler、multipath、HA、udev、自动角色切换配置。上游原模板 usage-count yes 和示例 handler 不照搬。U08 实测配置解析，U05 验证 conffiles 及升级保留行为。COPYING 作为 GPL-2.0-or-later 许可证文本交付。

## 03 运行时合同

[持久化评估及实机决策](05-u02-state-directory-options.md)：部署层负责 /var/lib/drbd 持久状态；/var/run/drbd、/var/lock 保持易失，部署层负责必要初始化。APK 不携带 /var 目录、实际状态、挂载/启动脚本。不修改 --localstatedir=/var。

## 04 外部依赖审核

- ELF：上游 make 链接命令未显式引入外部目标库；候选仅 +libc（OpenWrt 默认工具链依赖由框架处理）；以 readelf NEEDED/SDK 自动依赖检查及 U04/U05 复核，不能提前断言无 libgcc 等依赖。
- /bin/sh：Linux helper 执行使用 sh -c；普通 OpenWrt 基础环境已提供。Alpine bash 依赖包含其全量辅助脚本；本项目未交付那些脚本，构建时 Bash 不等同运行时 Bash，不预加 +bash。
- modinfo -F version drbd（/proc/drbd 不存在时的 v9 fallback）和 /sbin/modprobe drbd（v9/v84 setup 在某些调用中主动尝试加载模块）：[v9 drbdtool_common_linux.c](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/user/v9/drbdtool_common_linux.c)、[v9 drbdsetup_linux.c](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/user/v9/drbdsetup_linux.c)。OpenWrt [ubox](https://github.com/openwrt/openwrt/blob/f919e7899d0b6b0edbdc8fdef02b79737b123f6c/package/system/ubox/Makefile) 提供 alternatives；将其视为标准 PogoWrt 基础系统运行合同，非额外硬依赖，需在目标确认。无 APK 安装时 autoload，不等于 drbdsetup 命令永不尝试加载。U07/U08 必须审核实际命令并隔离模块加载，P02 才提供模块。
- pvs：drbdmeta 检测 LVM2 PV signature 时可能调用 sh -vxc pvs；与 metadata 防误覆盖逻辑有关，不能简单删除。LVM 工具由既有存储部署提供，非全部 DRBD 命令的硬依赖，未进行 PV 场景实测；P03/P06 必须验证安全拒绝及实际 pvs 兼容。proxy、plymouth/usplash、stty、用户配置 handler 等按功能或特定路径使用；未默认启用，不引入对应附加软件包。
- 未声明 kmod-drbd 依赖；无需 Pacemaker、OpenRC、systemd 或 udev。真实运行依赖仍待 U07/U08/P03 验证。

## 05 初版配方

package/drbd-utils/Makefile 使用正式 tarball、PKG_HASH、OpenWrt Build/Configure/Default 与 Build/Compile/Default(tools)，无 PKG_INSTALL，无上游 install。使用 SDK 原生 TARGET_* 参数而非强制复用探测 CFLAGS，新增 SDK flags 属正常工程变量；保留目标配置和 8.4 特性合同。INSTALL_BIN/INSTALL_DIR/INSTALL_DATA 显式 payload：5 ELF + 2 config + 1 license（另有 OpenWrt 框架自动 metadata）。源补丁仅 001/002，保留根 patches/ 为唯一来源；SDK 暂存时复制到 package/drbd-utils/patches。未修改 pogowrt-root、内核、设备或系统配置。

## 06 SDK 验证入口

scripts/build-u03-package.sh 从 u00.lock 下载、校验 SDK+源 tarball，验证两补丁锁，暂存配方与两补丁至 SDK package/drbd-utils/patches，预填 dl 源，make defconfig 后确认 CONFIG_PACKAGE_drbd-utils=m，make -j1 package/drbd-utils/compile V=s。暂不更新 feeds，仅 SDK 自带 toolchain 包及 libc；若 SDK 前置或依赖检查失败，按实际日志最小修订。保存完整日志、实际 SDK config、生成 config 文件、五 ELF 的 readelf/file/hash、APK 和 hash。没有安装到目标或执行 ARM。U03 workflow 先获得候选包，U03/U04/U05 仍逐项审核，不凭 green 状态自动结项。U06 严格复现性另做；官方 SDK 与最终自建工具链仍需复验。

    bash scripts/build-u03-package.sh "$(mktemp -d /tmp/pogowrt-u03.XXXXXX)"

## 07 正式收尾（2026-12-09）

U02.05.01–05 的设计及配方已完成。Run #1 原生编译和 mkpkg 成功，证据采集因 SDK AUTOREMOVE 失败；Run #2 仅关闭自动清理并细化证据输出，完整成功。详见 [U03 验收底本](07-u03-native-build.md)。五个原始 ELF 的 NEEDED 均为 libgcc_s.so.1、libc.so；实际 mkpkg 元数据 drbd-utils -> libc -> libgcc1，现有 +libc 足以闭合此 SDK 依赖，不增加新依赖。配置及持久化合同不变。U02.05 收尾不等于实际运行、升级、模块分派或持久化部署验收；后续 U04/U05/U07/U08/P03 仍分别验证。
