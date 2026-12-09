# U02.04 — 安装权限专项审核

日期：2026-12-09。状态：静态审核完成，三组暂存安装实验已设计，待 CI 验证。U02.05 不在本轮范围。

## 1. 原版与 Alpine 的差异

固定 LINBIT 源码 tag commit 409097fe02187f83790b88ac3e0d94f3c167adab：[v9 Makefile.in](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/user/v9/Makefile.in)、[v84 Makefile.in](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/user/v84/Makefile.in)、[scripts/Makefile.in](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/scripts/Makefile.in)。Alpine [permissions patch](https://github.com/alpinelinux/aports/blob/d1bfe4195d0a52990a4513afcc62e5be1fbafd94/main/drbd-utils/drbdsetup-permissions.patch) 仅移除 v9 的 haclient 条件分支，不覆盖 v84；[APKBUILD](https://github.com/alpinelinux/aports/blob/d1bfe4195d0a52990a4513afcc62e5be1fbafd94/main/drbd-utils/APKBUILD) 使用全量 make DESTDIR=... install。

| 文件 | 无 haclient | 有 haclient | Alpine 补丁覆盖 |
|---|---|---|---|
| /sbin/drbdadm | 0755 | 0755 | 是 |
| /sbin/drbdsetup | 0755 | 4750 / haclient | 是 |
| /sbin/drbdmeta | 0755 | 4750 / haclient | 是 |
| /lib/drbd/drbdadm-84 | 0755 | 0755 | 否 |
| /lib/drbd/drbdsetup-84 | 0755 | 4750 / haclient | 否 |

0755 分支不显式设置 UID/GID；4750 是 setuid 而非 setgid。实际所有权取决于安装上下文。原版 make install 在关闭 udev、HA、init 集成后仍会安装 drbd.conf、global_common.conf、multipath 配置及通知、snapshot、fencing 等辅助脚本/链接。因此不能以 configure --with-initscripttype=none 等同于五个二进制的最小封装。

## 2. OpenWrt 封装机制审核

SDK 固定源码 commit f919e7899d0b6b0edbdc8fdef02b79737b123f6c：

- [rules.mk](https://github.com/openwrt/openwrt/blob/f919e7899d0b6b0edbdc8fdef02b79737b123f6c/rules.mk#L332-L336)：INSTALL_BIN=install -m0755；INSTALL_DIR=install -d -m0755；INSTALL_SUID 是单独的 4755 操作，不应使用。
- [package.mk](https://github.com/openwrt/openwrt/blob/f919e7899d0b6b0edbdc8fdef02b79737b123f6c/include/package.mk#L380-L384) 与 [package-defaults.mk](https://github.com/openwrt/openwrt/blob/f919e7899d0b6b0edbdc8fdef02b79737b123f6c/include/package-defaults.mk#L150-L155)：只有启用 PKG_INSTALL 才默认运行上游 install。候选方案不启用 PKG_INSTALL，直接使用 Package/.../install 从构建目录白名单复制。
- [package-pack.mk](https://github.com/openwrt/openwrt/blob/f919e7899d0b6b0edbdc8fdef02b79737b123f6c/include/package-pack.mk#L593-L609)：APK 由 fakeroot + apk mkpkg 从包目录构建。实际 APK 的 UID/GID、mode 和安装后结果仍属于 U05，不能由 INSTALL_BIN 一项推断完整验收。
- OpenWrt 自动生成通用包生命周期脚本；“无自动启动”指不交付 DRBD init/rc.d 脚本、不添加自定义启动/加载动作，不表示 APK 没有框架生成的通用脚本。后续检查 payload 与脚本。

静态结论：不采用 Alpine permissions patch，优先绕开上游 install，从五个已构建文件显式 INSTALL_BIN 到最终路径；无需扩大 patch 到 v84。配置样例、辅助脚本、运行时目录和依赖是否需要单独显式纳入，属于 U02.05 的设计，不在本轮认定五个 ELF 足以运行全部业务。

## 3. 实测设计（权限不触及宿主或目标）

复用 U02 double 的完整构建，新增 permissions variant。仅在 disposable CI runner 安装 native fakeroot、按需创建 haclient group；脚本本身不创建系统组、不以真 root 执行，不执行任何 ARM 程序。三个独立临时 DESTDIR：

| 实验 | 操作 | 预期 |
|---|---|---|
| P-A | fakeroot 下原版 make install，PATH 中 getent shim 仅对 haclient 查询返回 absent | 五个程序 0755、无 setuid/setgid；记录全部额外文件 |
| P-B | fakeroot 下原版 make install，真实 getent 可找到 runner haclient | 三个敏感程序 4750、模拟 root:haclient，其余 0755 |
| P-C | fakeroot 下以与 INSTALL_BIN/INSTALL_DIR 等价的 install 命令从构建目录直接复制五个文件 | 五个程序 0755、模拟 0:0；严格五文件白名单，无特殊模式、符号链接或其他文件 |

三组均在同一 fakeroot 会话内读取 metadata，比较源文件内容；分别归档 inventory、特殊权限清单、完整 install 日志。真实宿主文件仍属普通用户，模拟 UID/GID 不等于 APK 实测。P-A/P-B 的 upstream make install 仅写入独立 DESTDIR，经过静态审核，不触发服务；P-C 不运行上游 install。只使用 U02.03 两份已验收 C 补丁。

本地实验前置：普通用户、预装 fakeroot，已有 haclient 组；本地脚本不会自动创建组。CI 默认 permissions；可手动选 single/double 重现历史构建。

    bash scripts/probe-u02.sh "$(mktemp -d /tmp/pogowrt-u0204.XXXXXX)" permissions

## 4. 退出条件

真实构建后的三组对照全部达到预期、日志审核无额外特殊权限或路径异常，才能正式 U02.04 PASS；若失败，定位是 fakeroot/实验环境还是安装逻辑，再决定修订。未生成 APK、未修改正式 package Makefile、未加入权限 patch、未安排实机或内核操作。
