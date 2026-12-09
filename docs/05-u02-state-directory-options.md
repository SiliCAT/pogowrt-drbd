# U02.05 前置评估 — DRBD 状态目录持久化

日期：2026-12-09。状态：**已冻结部署层职责；不阻塞软件包工程。** 具体 bind mount/symlink 尚待部署专项验证。

## 源码事实

固定 drbd-utils commit 409097fe02187f83790b88ac3e0d94f3c167adab：

- [configure.ac](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/configure.ac#L447-L473) 同时从 localstatedir 派生 DRBD_LIB_DIR=$localstatedir/lib/drbd、DRBD_RUN_DIR=$localstatedir/run/drbd、DRBD_LOCK_DIR=$localstatedir/lock，并 AC_DEFINE 到生成头文件。没有发现该版本独立设置 DRBD_LIB_DIR 的 configure 选项；不能假设 --localstatedir 只改变一个目录。
- [path_linux.c](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/user/shared/path_linux.c) 返回上述路径；v84 同时有直接使用宏的代码。
- [shared_tool.c](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/user/shared/shared_tool.c#L201-L315) 的 lk_bdev_path/save/load/delete 管理 drbd-minor-*.lkbd（后端容量、设备名、适用时 UUID），用于后端 resize 后内部元数据位置恢复。不是复制元数据本身。保存失败可能导致恢复困难；不能以 tmpfs 缓存对待。
- [v9 registry.c](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/user/v9/registry.c)、[v84 registry.c](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/user/v84/registry.c) 将 minor/resource 配置链接放在 DRBD_RUN_DIR（旧注释可能仍称 /var/lib/drbd）。运行时注册与锁无需跨重启保留。
- usage-count node_id 位于 DRBD_LIB_DIR，是统计标识，不是复制协议配置 node-id。关闭 usage-count 并不消除 .lkbd 持久化需求。
- OpenWrt SDK 对应 [base-files Makefile](https://github.com/openwrt/openwrt/blob/f919e7899d0b6b0edbdc8fdef02b79737b123f6c/package/base-files/Makefile#L223-L229) 存在 /var -> tmp 或 /var/run -> /tmp/run 布局分支，boot 创建运行时目录。实际 pogowrt-root 布局及存储尚待 findmnt/readlink 验证，不能仅根据默认发行版假定本机状态。

## 方案比较

A：保持 --localstatedir=/var，持久介质上的专用目录 bind mount 至 /var/lib/drbd；若有专用文件系统可直接挂载。仅改变部署层，不增加源码补丁或改变 ELF。必须在每次启动创建易失挂载点，并确保独立持久设备已挂载、目标可写且来源正确后才允许有状态的 DRBD 操作。不能依赖正在被 DRBD 复制的设备、待启动的上层 NFS/iSCSI 或 DRBD 自身才能提供的存储。若根存储本来持久，可用其专用目录（仅举例 /srv/drbd-state），不必划新分区。禁止失败时退回 tmpfs；root:root 0700 候选目录，不能将 .lkbd 和其他节点混用。

B：将 DRBD_LIB_DIR 单独改为独立持久路径，例如 /etc/drbd-state 或 /srv/drbd-state（仅候选；必须验证实际底层持久性/写入耐久性）。原版 --localstatedir=/srv/... 会连带修改 run 和 lock，不建议。若选择 B，需对 configure.ac 及发布包生成 configure（或明确受控再生成）增加独立路径机制，或经审核的生成 config.h 单点覆盖；审计所有宏使用、硬编码、v9/v84 一致性、包装/脚本/升级与迁移，避免额外 build-time 修订漂移。不能简单以 Makefile 环境 DRBD_LIB_DIR=... 代替 C 宏。路径改变无法解决底层持久介质未挂载或未就绪。

建议优先 A（若实际 /var/lib/drbd 已持久，则无需额外挂载）；B 作为未来针对 OpenWrt 原生状态目录适配的候选。仅绑定 lib，不绑定整个 /var，不持久化 /var/run/drbd 和 /var/lock。rootfs/APK 不携带实际节点状态，不在 postinst 自动启动/挂载 DRBD。挂载和准入属于部署层后续单独设计，不在 U02.04 收尾中执行。

## 后续最小验收

1. 只读确认 /var、/tmp、/var/lib、候选持久路径的 readlink、findmnt、df、实际文件系统与重启行为，判断是否存在启动循环依赖。
2. 非生产环境验证挂载点创建、正确来源、权限、可写、重启后状态文件保持，故意缺失介质时拒绝有状态的 DRBD 操作；仅测试哨兵文件，不碰生产 DRBD 元数据。
3. 再在 U07/U08 及后续存储集成验证真实 .lkbd 的生成/读取和恢复、运行时注册及锁不跨重启；独立验证 U05 APK payload/ownership，不将持久数据打入包。

## 实机调查与决策（2026-12-09）

PogoWrt 实机：/var -> tmp，/var/lib -> /tmp/lib（调查时目录未创建），/var/run -> /tmp/run，/var/lock -> /tmp/lock；/tmp 为 tmpfs 57.9 MiB。/ 为 overlay，/overlay 为 /dev/dm-4 XFS rw，272.0 MiB、可用 245.2 MiB；/boot 为只读 vfat，/rom 为 squashfs。fstab 当时仅 local_swap。此为用户提供的实机只读输出，不等同于跨重启验证。

冻结：--localstatedir=/var；不引入额外路径补丁；持久状态映射由 PogoWrt 部署层管理；优先候选持久根目录 /srv/drbd-state，bind mount 与符号链接暂不决选；先确认 dm-4 不依赖 DRBD 并验证重启持久性，失败即拒绝有状态操作。APK 不携带 /var/lib/drbd 或节点状态，不创建挂载/启动业务。U02.05.03 的软件包路径合同已确定，实际持久化验收移出构建关键路径，部署阶段仍是有状态操作的前置门槛。
