# PogoWrt — DRBD 原生块设备复制能力移植与技术准入研究：立项报告

- 版本：v0.1
- 日期：2026-12-09
- 项目：[`SiliCAT/pogowrt-drbd`](https://github.com/SiliCAT/pogowrt-drbd)
- 状态：立项；尚未构建、安装或实机验收
- 首要任务：以 Alpine 的成熟 drbd-utils 软件包为底本，完成 OpenWrt ARMv5/musl 用户空间移植

## 1. 立项结论与决策

DRBD 将是 Pogoplug 长期存储平台的主要业务之一，也是全面采用 OpenWrt 取代 Debian 的硬性准入条件。官方软件仓库缺少 DRBD 封装，不等于内核或架构不支持 DRBD。

已有源码证据表明，第一代实现应选用 Linux 原生 DRBD 8.4.11 + drbd-utils 9.22.0，不移植外置 DRBD 9 内核模块，不修改数据复制算法。主要未知量是用户空间在现代 OpenWrt ARMv5/musl 工具链下的构建和运行、低内存下的稳定性及灾难恢复正确性。

**第一阶段优先移植 Alpine 的用户空间软件包，暂不进行内核构建。** 如果该阶段能够通过交叉编译、打包及 ARMv5 实机执行验收，项目的可行性将显著增加；但此结果不代表 DRBD 复制功能或生产准入已经通过。

## 2. 背景、目标和边界

Pogoplug V4 仅需承担有限的基础设施业务：LVM、Btrfs 子卷/快照/RAID1、XFS、NFS、LIO、rsyslog、HTTP/TFTP 和 DRBD。现有 OpenWrt 系统具有较大的内存余量，但与 Debian 的比较还不是同负载 A/B 试验。两台设备均使用人为设定的 16 MiB MIN 内存保护水位，不能通过降低水位掩盖新业务资源开销。

目标业务包括 ESXi 上 Talos MGR、MDS、OSD 节点的系统盘复制，Control Plane、MON 及 OSD 数据盘不在本课题的备份业务范围内。第一期三个 32 GiB VMDK，拟使用独立约 120 GiB Datastore；更长期的复制容量研究目标为 200～320 GiB。最终容量需以实测、磁盘空间及故障域设计为准。

候选生产结构（尚未实施）：

    ESXi VMDK
        |
        NFS (sync)
        |
        XFS
        |
        DRBD Primary ---- 异步复制 ---- DRBD Secondary
        |                                  |
        LVM RAID1                          独立 LV
        |                                  |
        本地双盘                           独立物理备份设备

DRBD 是块镜像而不是历史备份；逻辑损坏和误删同样会传播，需另外设计一致性快照、保留策略与恢复流程。不引入自动故障转移、双 Primary、Pacemaker、LINSTOR 或集群文件系统。不把现有 NFSROOTS、HOME、VAULT 或 LIO 生产卷直接纳入实验。

## 3. 已知技术基线

| 项目 | 研究基线 | 证据状态 |
|---|---|---|
| 硬件 | Pogoplug V4 / Feroceon 88FR131 / ARMv5TE / 单核 / 128 MiB | 实机 |
| OpenWrt | v25.12.0，kirkwood/generic，arm_xscale_musl_eabi | 现有构建体系 |
| OpenWrt 源码基线 | 4da53efc2fe744601e6189492dbd06b8930d72b8 | pogowrt-root 工作流 |
| PogoWrt 内核 | Linux 6.12.71 | 实机基线 |
| Debian 参照 | Debian Trixie armel，Linux 6.17.7-kirkwood-tld-1 | 实机 |
| DRBD 8.4.11 | Debian 已存在 drbd.ko，Linux v6.12 源码同版本 | 尚未加载或复制验收 |
| 管理工具 | drbd-utils 9.22.0 | Debian APT 候选 9.22.0-1.1；Alpine 3.17 有同版本移植 |
| 内存水位 | vm.min_free_kbytes=16384，watermark_scale_factor=10 | 人为设定，实验保持不变 |
| 生产复制策略 | 双节点、单 Primary，Protocol A 候选 | 待验证 |

参考 Linux v6.12 的 `include/linux/drbd_config.h` 定义 REL_VERSION 为 8.4.11、协议范围 86～101；最终以实际构建的内核模块为准。Kconfig 依赖 PROC_FS、INET，选择 LRU_CACHE、LIBCRC32C，没有 64 位专属限制；认证需另选相应 Crypto API 算法。Bitmap 实现包含显式 32 位处理。Debian 的现成 ARMv5 模块只是构建证据，不是可靠性证据。

## 4. 第一阶段：Alpine 用户空间软件包移植（P01）

### 4.1 冻结参考输入

采用 Alpine 3.17 的 drbd-utils 9.22.0-r1，而不是把 Alpine ARM 二进制直接安装到 OpenWrt。Alpine 的 ARM32 构建目标不等同于 ARMv5TE，APK 格式相似也不代表包或 ABI 兼容。

参考目录：[Alpine aports 固定 Commit](https://github.com/alpinelinux/aports/tree/d1bfe4195d0a52990a4513afcc62e5be1fbafd94/main/drbd-utils)。

| 文件 | Git blob SHA | 用途 |
|---|---|---|
| APKBUILD | 8bc563d117e6755d71106a37b0a0038a10d5e06b | 原始构建、依赖、安装规则及哈希 |
| drop_use_of_GLOB_MAGCHAR.patch | 7f1cf9416e8b76d832233e13c2e17e5d | musl 兼容 |
| drbdsetup-permissions.patch | ca0a3642acab105dd023890d40f735a118ac5893 | 打包权限 |
| drbd.initd | 参照 APKBUILD 中的 SHA512 | OpenRC 参考，不直接移植 |

上游源码：[LINBIT drbd-utils v9.22.0](https://github.com/LINBIT/drbd-utils/tree/v9.22.0)。

原始源码 tarball：`https://pkg.linbit.com/downloads/drbd/utils/drbd-utils-9.22.0.tar.gz`。Alpine APKBUILD 记录的 SHA512：

    41a6a709aab99af75ce9c3a17741b40f76c8b218091a96ad47d31ee2a47a7124ce124f2a08ef857a890ae93b96625ba06d23db70b8686d52e1d3070db89562e6

这是参考包声明值，尚未重新下载并校验。构建前必须校验原始 tarball、补丁，计算并冻结 OpenWrt 配方需要的 SHA256，同时保存来源、版本、许可证和改动记录。保留 GPL 及其他适用许可证和源码交付义务。

### 4.2 移植原则：Alpine 底本 + 最小必要修订

Alpine 参考配方只有两个补丁和一个 OpenRC 启动脚本：

- `drop_use_of_GLOB_MAGCHAR.patch`：来自 LINBIT 上游提交 [33d5e8f7066116bd0a706c7cdda4950895164d34](https://github.com/LINBIT/drbd-utils/commit/33d5e8f7066116bd0a706c7cdda4950895164d34)，涉及配置 include 的 glob 解析，避免 GNU libc 专有 GLOB_MAGCHAR。先确认补丁是否已包含于实际源码，再应用；不得重复应用。
- `drbdsetup-permissions.patch`：去除 v9 安装规则对宿主 haclient 组及 SUID 的依赖。8.4 后端有类似安装逻辑，需独立审计；最终管理程序统一 root 所有、0755，不允许 SUID/SGID。
- `drbd.initd`：仅供理解服务流程，P01 不引入 OpenRC、procd 服务或自动资源激活。

优先保持原版 C 源码；只有可复现的构建/运行缺陷才允许增加有依据的兼容补丁。不要通过关闭关键编译检查、伪造 ABI 或删掉关键功能换取编译成功。

### 4.3 构建目标

优先采用与 v25.12.0 kirkwood/generic、arm_xscale 相匹配的 OpenWrt SDK，在 amd64 GitHub Actions 环境交叉构建。官方 SDK 可用于用户空间先行验证；最终仍需在项目实际工具链和固定构建基线上复验。SDK 的 URL、SHA256、工具链版本、目标 ABI 及可重复构建所需输入应在实施时冻结。

候选 configure 选项（已在 v9.22.0 configure.ac 中确认；实际构建需验证组合效果）：

    --with-distro=generic
    --with-84support
    --without-83support
    --without-udev
    --without-xen
    --without-pacemaker
    --without-heartbeat
    --without-rgmanager
    --without-bashcompletion
    --without-manual
    --without-drbdmon
    --with-initscripttype=none
    --with-systemdunitdir=no

另需设置正确的 --build/--host、目标 CC/CFLAGS/LDFLAGS、sysroot、DESTDIR、安装路径及本地状态目录。不要把宿主环境探测结果带入目标包。核心构建使用 C、Make、Flex、Linux UAPI 头文件；文档及监控工具的构建依赖可按裁剪结果省略。Alpine 运行依赖包含 Bash；OpenWrt 包依赖根据实际 ELF NEEDED 和保留脚本审核，不凭猜测增加库。

### 4.4 必须保留的功能与安装内容

| 文件 | 功能 |
|---|---|
| /sbin/drbdadm | 通用管理入口、版本识别 |
| /sbin/drbdsetup | 通用管理工具 |
| /sbin/drbdmeta | 共享元数据工具 |
| /lib/drbd/drbdadm-84 | 8.4 管理后端 |
| /lib/drbd/drbdsetup-84 | 8.4 Netlink 管理后端 |

上述安装路径是拟定合同，需与编译时查找路径一致。内核默认 helper 为 /sbin/drbdadm。不能只复制三个通用二进制、漏掉 8.4 后端，也不应为缩小磁盘占用提前删除 v9 入口。保留必要配置样例、许可证及实际必需的 helper；不能隐含安装或执行未经审核的服务、热插拔脚本、资源配置和网络操作。

/var/run/drbd 和 /var/lock 属运行期目录；/var/lib/drbd 中的 md-toc、资源登记等记录须审查持久化需求。OpenWrt 的 /var 通常易失，不能直接沿用 Debian 路径假设。P01 先确定目录合同，正式资源持久化在后续阶段完成。

### 4.5 P01 实施顺序及逐项验收

| ID | 工作 | PASS 条件 |
|---|---|---|
| U00 | 固定源码、Alpine 配方、补丁、SDK | 来源、版本和哈希完整可复核 |
| U01 | 原版构建探测 | 取得可复现的构建结果；如失败，保留完整日志及具体错误 |
| U02 | 移植 Alpine 补丁与 OpenWrt package Makefile | 每个修改可追溯，兼容修复与封装修订分开 |
| U03 | ARMv5/musl 交叉编译 | 五个必要程序完整链接成功 |
| U04 | ELF 静态审核 | ELF32、ARM EABI、ARMv5 兼容指令及 soft-float；无宿主架构/glibc 依赖；检查动态解释器与 NEEDED |
| U05 | 软件包封装 | OpenWrt APK、清单、依赖、权限、安装路径完整；不依赖尚未存在的 kmod-drbd 包，不自动加载内核模块 |
| U06 | 构建回归 | 固定输入可重复构建，记录工具链、配置、日志、包及二进制哈希 |
| U07 | ARMv5 实机执行 | 现有 PogoWrt 或隔离测试镜像中五个 ELF 均能启动，无 SIGILL、动态链接错误或异常退出 |
| U08 | 配置解析及 dry-run | 用隔离样例检查 8.4 后端解析、命令生成、通配 include；未加载 DRBD 时不得假报内核功能通过 |
| U09 | P01 验收报告 | 列出全部 PASS/FAIL/未测，明确后续内核验证的条件 |

U01 是探测步骤，不要求原版一定成功；U02 不为无实际必要的修订而扩大补丁。U07 使用版本、帮助及已审核的非破坏性调用。U08 可显式调用 8.4 后端，实际通用入口识别内核并分派仍需 P02/P03 验证。不得运行 create-md、up、primary 或任何写入生产设备的命令。交叉编译 PASS、APK PASS、实机工具 PASS 应分别记录。

首阶段交付：OpenWrt package 配方、最小补丁集、手动触发 CI 工作流、APK、ELF/依赖/权限清单、完整日志、哈希及实机报告。首轮不要求编译整个固件。先通过 GitHub Actions Artifact 交付；不发布为正式生产包。

**P01 退出条件：U00～U09 完成，关键用户空间验收通过；若失败，记录可复现阻塞点，分析是否属于小规模兼容修复或无法接受的长期维护负担，再决定是否进入内核阶段。**

## 5. 后续研究路线（非本次实施）

| 阶段 | 任务 | 准入标准 |
|---|---|---|
| P02 | Linux 原生 DRBD 8.4.11 内核模块封装 | CONFIG_BLK_DEV_DRBD=m；处理 LRU_CACHE、LIBCRC32C 及所需 Crypto；与最终内核 ABI 一致 |
| P03 | 内核与用户空间联调 | /proc/drbd、设备节点、Netlink、8.4 分派、元数据操作正确 |
| P04 | 双节点基本复制 | Debian ↔ OpenWrt，初始同步、增量写入、断线重连、数据校验；OpenWrt 两种角色均测试 |
| P05 | 低内存与性能 | 32/120/200/320 GiB、空闲、增量、全同步、拥塞及多业务并发 |
| P06 | 故障与恢复 | 断电、网络中断、磁盘错误、分裂脑、受控恢复及重接入 |
| P07 | 生产业务等价性 | LIO/NFS 业务共存，长期观测、备份端恢复 VMDK，最终 OpenWrt ↔ OpenWrt |
| P08 | 与 pogowrt-root 集成 | 固定源码和 feeds，同源内核与 APK、ImageBuilder 产物可复现，独立角色配方 |

P02 使用原生内核代码，不引入 DKMS 或 DRBD 9 外置模块。模块封装应采用 OpenWrt KernelPackage，依赖随最终配置处理，核查实际模块符号/ABI。第一阶段不要修改 pogowrt-root 主仓库；后续集成使用独立实验分支。ImageBuilder 只组装已构建的匹配内核及包，不能自行增加内核能力。

## 6. 运行资源与策略风险

DRBD 8.4 的 Bitmap 粒度为 4 KiB/bit。按每端一个双节点资源计算，不含其他开销：

| 逻辑容量 | 单端 Bitmap |
|---:|---:|
| 32 GiB | 1 MiB |
| 120 GiB | 3.75 MiB |
| 200 GiB | 6.25 MiB |
| 320 GiB | 10 MiB |

Bitmap 按逻辑容量而非已写入数据计算，底层 RAID1 不使其翻倍。多资源需合计并考虑页粒度开销。另有模块内存池、活动日志、请求对象、TCP 缓冲等。max-buffers 是节流阈值而非严格内存上限；不能将其等同于总内存占用。

按阶段记录 MemAvailable、Slab/SUnreclaim、内核栈、VmallocUsed、Swap、直接回收、allocstall、OOM、CPU、网络重传、I/O 延迟。保持既有保护水位及生产 NFS/LIO 配置。分别验证单资源、多资源、稳态、全量同步、异常链路及恢复。容量测试只在独立测试 LV 上进行。

Protocol A 仅是候选，必须验证 TCP 拥塞反压、延迟、远端落后量与 RPO；pull-ahead 作为后续专项，不预设为正式策略。禁止自动强制提升状态不明的资源。复制状态 Inconsistent、Outdated 或无法判断时，不得将镜像宣称为可恢复的最新副本。生产端持久化语义保持 NFS sync、正常 flush/barrier，不通过关闭持久化换取跑分。

## 7. 启停及恢复合同（后续设计）

Primary：物理磁盘就绪 → LVM RAID1 激活 → DRBD 资源建立 → 数据权威和角色校验 → 受控 Primary → XFS 挂载 → NFS 发布。
关闭顺序：停止客户写入 → 撤销发布 → 同步并卸载 XFS → 降级 → DRBD down → LVM 停用。

Secondary 不挂载生产 XFS，不直接写入 DRBD 下层设备。需要恢复时先隔离原 Primary、防止双写；优先使用受控快照或复制出的恢复卷，验证文件系统及 VMDK，禁止未经批准的反向同步。断线、重启、重同步及分裂脑均应使用非生产测试资源演练。

OpenWrt 不要求 systemd、udev、OpenRC 常驻管理框架；数据面由内核维持。但服务生命周期、设备节点、持久状态及 helper 仍必须明确实现和验收。NFS 发布必须依赖真实挂载完成，避免意外发布根文件系统中的空挂载目录。

## 8. 风险及停止条件

| 风险 | 当前判断 | 处置 |
|---|---|---|
| musl / GNU 扩展 | Alpine 已有上游修复先例 | 复用已审核补丁 |
| ARMv5 指令、原子操作、32 位偏移/time64 | 尚未验证 | ELF、实机和大容量元数据测试 |
| 新 GCC / UAPI 兼容 | 尚未验证 | 按具体错误最小修订 |
| 8.4 管理后端遗漏 | 已识别 | 五个二进制及路径验收 |
| 低内存、拥塞影响生产 | 高关注 | 逐层测量、压力和隔离试验 |
| DRBD 8.4 长期维护 | 旧分支生命周期风险 | 跟踪内核安全修复、固定基线和回归；不把内核存在等同于商业支持 |
| DRBD 9 的 32 位支持 | 不作为第一阶段路线 | 仅长期跟踪，不预设升级可行 |
| 副本不是历史备份 | 架构固有约束 | 独立一致性快照及恢复验收 |

如果必须大规模修改核心算法、无法稳定处理大设备元数据、出现不可接受的资源反压或数据一致性问题，停止推进生产准入，保留 Debian 方案。构建成功不是降低一致性标准的理由。

## 9. 参考资料与证据

- [Linux v6.12 DRBD Kconfig](https://github.com/torvalds/linux/blob/v6.12/drivers/block/drbd/Kconfig)
- [Linux v6.12 drbd_config.h](https://github.com/torvalds/linux/blob/v6.12/include/linux/drbd_config.h)
- [Linux v6.12 drbd_bitmap.c](https://github.com/torvalds/linux/blob/v6.12/drivers/block/drbd/drbd_bitmap.c)
- [Linux v6.12 drbd_int.h](https://github.com/torvalds/linux/blob/v6.12/drivers/block/drbd/drbd_int.h)
- [Linux v6.12 drbd_main.c](https://github.com/torvalds/linux/blob/v6.12/drivers/block/drbd/drbd_main.c)
- [LINBIT v9.22.0 configure.ac](https://github.com/LINBIT/drbd-utils/blob/v9.22.0/configure.ac)
- [LINBIT v9.22.0 user/v84/Makefile.in](https://github.com/LINBIT/drbd-utils/blob/v9.22.0/user/v84/Makefile.in)
- [LINBIT v9.22.0 user/v9/Makefile.in](https://github.com/LINBIT/drbd-utils/blob/v9.22.0/user/v9/Makefile.in)
- [LINBIT v9.22.0 drbdmeta.c](https://github.com/LINBIT/drbd-utils/blob/v9.22.0/user/shared/drbdmeta.c)
- [Alpine 固定版本移植目录](https://github.com/alpinelinux/aports/tree/d1bfe4195d0a52990a4513afcc62e5be1fbafd94/main/drbd-utils)
- [DRBD 8.4 用户指南](https://linbit.com/drbd-user-guide/users-guide-drbd-8-4/)
- [OpenWrt v25.12.0 lib.mk](https://github.com/openwrt/openwrt/blob/v25.12.0/package/kernel/linux/modules/lib.mk)
- [pogowrt-root 构建工作流](https://github.com/SiliCAT/pogowrt-root/blob/main/.github/workflows/build.yml)

## 10. 立项状态

本报告基于已完成的源码调查、Alpine 移植先例及实机静态基线。未进行源码 tarball 再校验、交叉编译、APK 生成、模块加载、真实复制或故障试验。本文所列路径、软件包拆分与 CI 设计为实施候选；具体实现应遵循最小改动原则并记录证据。

**下一步唯一实施任务：P01 — 将 Alpine drbd-utils 9.22.0-r1 的用户空间软件包移植到 OpenWrt arm_xscale，先取得可审核的构建产物，再进行 ARMv5 实机非破坏性验收。**
