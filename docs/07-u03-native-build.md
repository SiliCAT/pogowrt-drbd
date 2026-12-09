# U03 — OpenWrt 原生构建正式验收

日期：2026-12-09。状态：**PASS，正式收尾**。

| 项目 | Run #1 | Run #2 |
|---|---|---|
| commit | f327113a8995b49e861125a22ea52498b1e2cd5a | 6959be6ac1c04c8146ba0d8630ead10dcfd1445e |
| run | [48388621738](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48388621738) | [48393674134](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48393674134) |
| job | 148605898349 | 148624094677 |
| SDK AUTOREMOVE | 默认开启 | 明确关闭 |
| package compile | 10.19 s，成功 | 10.07 s，成功 |
| 最终状态 | outputs / 1 | complete / 0 |
| artifact | 16327345943，17 文件，371327 bytes | 16328454481，26 文件，402109 bytes |

两轮 Runner 镜像版本相同，日志记录的 16 项宿主依赖版本相同。冻结 SDK、源码、两补丁、原生 recipe 均未变；两轮均 defconfig 选择 drbd-utils=m，补丁001 三个 hunk 偏移 -19，002 正常应用，五 ELF 链接完成，原生 install 白名单、依赖检查、rstrip 和 apk mkpkg 完成。第一轮 SDK 在 compile 结束时执行自动删除，证据阶段未能完成。修订只涉及 scripts/build-u03-package.sh，关闭 CONFIG_AUTOREMOVE，提前归档 APK/hash，细化证据阶段；第二轮通过。保留 13 条原有 C 警告（12 Waddress，1 Wmaybe-uninitialized），无新增兼容补丁。

Run #2 [Evidence](https://github.com/SiliCAT/pogowrt-drbd/actions/runs/48393674134/artifacts/16328454481)，ZIP SHA256 3465db597ef493f2666891c87d0d9efa47e033f8bacd31b33c6610e05b8dc81a。候选 APK drbd-utils-9.22.0-r1.apk，SHA256 7191edd3ecd0ead3093bd5a28c76fef455d0a52458020f183a64aceb83d5fdf6。上述来自完整日志及 Artifact 元数据；当时未独立解包。原始 ELF 均 ELF32 little-endian ARM EABI5 soft-float，Tag_CPU_arch v5TE，解释器 /lib/ld-musl-arm.so.1，NEEDED libgcc_s.so.1 与 libc.so，无 RPATH/RUNPATH/TEXTREL，EXEC 非 PIE，GNU_STACK RW、GNU_RELRO、BIND_NOW。五项原始 ELF SHA256 记录于 inputs/u03-artifact.lock.json。

U03 PASS 为成功取得 SDK 原生交叉编译与候选 APK，并完成原始证据采集；不代替最终交付 ELF、权限、脚本、包签名信任或实机执行验收。U04/U05 使用固定 Artifact，无须重新编译。U06 复现性、U07 ARM 实机、U08 配置解析/干跑以及实际自建工具链仍待验收。
