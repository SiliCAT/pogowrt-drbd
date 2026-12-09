# U01 — 原版用户空间构建探测

日期：2026-12-09。状态：**U01 研究验收 PASS；原版构建 FAIL（已定位 musl 兼容缺陷）**。

## 前置条件

U00 已 PASS，源码 SHA256 回填 commit [ec8ee35](https://github.com/SiliCAT/pogowrt-drbd/commit/ec8ee35c724353f35f62d0dba10a239742b667de)；锁定后第二轮 [U00 run #2](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48376546044) 已成功。U01 只消费 [inputs/u00.lock](../inputs/u00.lock) 中的 LINBIT 正式 tarball 和官方 SDK，分别校验 SHA256+SHA512、SHA256。不重新下载仅供 U02 参考的 Alpine 补丁。

## 实验合同

| 维度 | 本轮固定条件 |
|---|---|
| 源码 | drbd-utils 9.22.0 正式发布 tarball，零补丁，不运行 autogen |
| SDK | OpenWrt 25.12.0 kirkwood/generic，GCC 14.3.0 |
| Build / Host | amd64 Linux / arm-openwrt-linux-muslgnueabi |
| CFLAGS | -Os -g -mcpu=xscale -mfloat-abi=soft |
| 目标 | upstream make -j1 tools |
| 功能 | 保留 v9 通用入口与 8.4 后端，关闭 8.3、文档、DRBDmon、HA/udev/服务集成 |
| 安装 | 无；不生成 APK，不执行 ARM ELF，不加载内核模块 |

已审核上游 [configure.ac](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/configure.ac)、[Makefile.in](https://github.com/LINBIT/drbd-utils/blob/409097fe02187f83790b88ac3e0d94f3c167adab/Makefile.in) 及 v9/v84/shared Makefile。使用发行归档自带 configure；指定 generic 避免宿主发行版识别，禁用 pkg-config 宿主包探测。采用 SDK 交叉编译器自身的头文件/链接路径，不伪造 configure cache 或指定宿主 UAPI 路径。make tools 是上游完整用户空间构建目标（shared → v9 → scripts → v84），有 check-submods 前置但不从归档拉取 Git submodules。串行执行便于定位首个失败；不强行绕过失败以探测后续后端。

## 步骤

1. 校验固定的两个归档并解压。
2. 检查 SDK 路径、目标三元组、版本及搜索路径。
3. 最小 C 程序（stdio 和 linux/genetlink.h）交叉编译链接，记录 readelf；不执行目标程序。此步只用于隔离工具链环境问题，不是 U04。
4. 执行原版 configure，保留完整配置日志及生成文件。
5. 执行 make -j1 tools，保留完整编译日志，首次失败后结束。
6. 记录五个目标二进制是否存在；若全部构建成功记录 file、SHA256（不作为 U04 验收）。

CI 使用 Ubuntu 24.04 和实际记录版本的原生构建依赖（APT 版本未固定，严格字节级可重复性属于 U06）；没有修改 U00 工作流和校验脚本。U01 工作流可手动运行，main 上探测脚本、工作流、输入锁修改时自动运行。

本地 amd64 Linux，预装 native gcc/make/flex/bison、curl、git、file、zstd 等：

    bash scripts/probe-u01.sh "$(mktemp -d /tmp/pogowrt-u01-evidence.XXXXXX)"

## 证据及判定

Artifact 仅交付日志和观察证据：输入锁、项目 commit、哈希、宿主包版本、工具链、smoke、configure 命令与 config.log、生成 Makefile/config.h、make.log、二进制观察清单、status.txt。临时源码和 SDK 清理，不分发任何二进制。本轮保留非零退出码，构建失败时 GitHub job 显示 failure，但 U01 研究任务可在错误可复现、原因明确后验收 PASS。输入或 SDK 环境失败不是 DRBD 源码缺陷，必须单独分类。

待审核：configure 是否成功、原版 make 是否成功、首个报错及代码归属、后端可见性、是否有足够证据进入 U02。GLOB_MAGCHAR 是已知候选兼容风险，而非预先认定的实际失败原因。permissions 补丁涉及 install，本轮不执行 install，故不能以本轮 make 结果判断其必要性。不得为使本轮通过而应用补丁。

## 首轮实测验收（2026-12-09）

- 基线 commit：[`91384a22c2d973af517d72160c4641d086a8d782`](https://github.com/SiliCAT/pogowrt-drbd/commit/91384a22c2d973af517d72160c4641d086a8d782)。
- [Run #1](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48377184041)，[Job probe](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48377184041/job/148565005464)，conclusion=failure，stage=make-tools，exit_code=2。
- [Evidence Artifact](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48377184041/artifacts/16320982346)：ID 16320982346，21 个文件，40631 bytes，SHA256 `0cbb53f9aefeccd1f1da8e1d9d035cdd863188597b67a09f35b0652dec209bef`，有效期至 2027-03-09。审核依据为完整 Job 日志、Artifact 元数据和上游源码，未独立解包 Artifact。

| 检查 | 结论 |
|---|---|
| 源码 SHA256+SHA512、SDK SHA256 | PASS |
| 解压、目标 GCC 14.3.0 | PASS |
| 最小 C 编译链接 | PASS：ELF32 ARM EABI5 soft-float、Tag_CPU_arch v5TE、/lib/ld-musl-arm.so.1 |
| configure | PASS：cross compiling=yes，getentropy/gethostbyname_r/linux/genetlink.h=yes，__free_fn_t=no（正常探测） |
| shared | PASS：scanner/buildtag 生成 |
| v9 scanner | PASS：drbdadm_scanner.o |
| v9 parser | FAIL：drbdadm_parser.o |
| 后续 v9、scripts、v84 | 未到达 |
| Artifact | PASS：上传成功 |

首个阻塞点为 user/v9/drbdadm_parser.c:1968，include_stmt() 内的 `glob_buf.gl_flags & GLOB_MAGCHAR`。musl 的 glob_t 无 gl_flags，且 GLOB_MAGCHAR 未定义；两个编译诊断归属同一 GNU libc 扩展依赖。未发现需要修订 SDK 或 configure 的实测证据。文档、clitest 缺失为非阻塞警告。

Alpine 固定补丁 [drop_use_of_GLOB_MAGCHAR.patch](https://github.com/alpinelinux/aports/blob/d1bfe4195d0a52990a4513afcc62e5be1fbafd94/main/drbd-utils/drop_use_of_GLOB_MAGCHAR.patch) 来自 [LINBIT 上游 33d5e8f](https://github.com/LINBIT/drbd-utils/commit/33d5e8f7066116bd0a706c7cdda4950895164d34)，仅修改 v9 parser（+20/-15），以 strchr 通配符判断替代 GNU 扩展。v84 原版 parser 未见 gl_flags/GLOB_MAGCHAR；但未编译，不得宣告兼容。权限补丁涉及 install，本次没有执行。

U01 研究目标达到：已取得原版构建基线和明确的首个源码错误。此结论不是用户空间编译 PASS；也不声称进行了第二次独立复跑。原始脚本和工作流保留不变。下一步按 [U02.01–03](03-u02-single-patch-probe.md) 单变量引入该补丁，其余权限和封装暂缓。
