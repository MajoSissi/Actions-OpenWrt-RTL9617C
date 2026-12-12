# Actions-OpenWrt-RTL9617C

用 GitHub Actions 编译 **Realtek RTL9617C（Taurus）** 10G-PON 光猫的原生 OpenWrt 固件（Linux 6.18）。

源码、feeds 与机型定义来自上游 [`lyq1996/rtl9617c-openwrt`](https://github.com/lyq1996/rtl9617c-openwrt)（默认分支 `refactor`，已内置 [`crysister/rtl9617c-packages`](https://github.com/crysister/rtl9617c-packages) 聚合源），同时兼容切换至 [`crysister/rtl9617c-immortalwrt`](https://github.com/crysister/rtl9617c-immortalwrt)。本仓库在保留 RTL9617C 全套原生硬件卸载的基础上，内置常用插件组合与 IPTV 列表定制，并与 Airoha AN758x 仓库（[`jsntit/Actions-OpenWrt-Pon`](https://github.com/jsntit/Actions-OpenWrt-Pon)）完全解耦，独立享有 10 GB Actions 缓存与独立 Release 管理。

一共三个 workflow，各管一件事：

| Workflow | 干什么 | 什么时候用 |
|---|---|---|
| **Toolchain Builder** | 只编工具链（约 20~40 分钟），结果存进缓存 | 上游升了 GCC / 改了 `toolchain/`，或者想提前把工具链准备好 |
| **RTL9617C OpenWrt Builder** | 编固件并发布 Release（tag 前缀 `rtl9617c-`） | 平时编固件都走这个 |
| **Update Checker** | 每 6 小时自动检查 `lyq1996/rtl9617c-openwrt@refactor` 新提交并提醒（不自动触发构建） | 自动巡检或手动检查上游更新 |

工具链编一次可以一直复用，固件构建会自动跳过那一段。两者通过**工具链指纹**（`.github/scripts/toolchain-fingerprint.sh`）对上同一份缓存。

---

## 快速开始

### 平时编固件

1. 打开仓库的 **Actions** 页面，左侧选 **RTL9617C OpenWrt Builder**
2. 点 **Run workflow**，核对参数（默认分支 `main`）：
   - **source**：默认 `lyq1996/rtl9617c-openwrt`（也可选 `crysister/rtl9617c-immortalwrt` 或 `fork`）
   - **branch**：默认 `auto`，**按 `source` 自动切换**（`lyq1996` → `refactor`，`crysister` → `master`），无需手动修改；需要编指定分支时才手填覆盖
   - **soc**：`rtl9617c`
   - **profile**：下拉选机型；选 `all` = 全部 3 款机型一起编
   - **profile_custom**：一般留空；上游新增下拉里还没有的机型时才填，**填了会覆盖上面的选择**
   - **config_file**：`auto`（自动加载 `configs/rtl9617c.config`）
   - **reuse_toolchain**：`true`（默认）= 命中缓存跳过工具链；`false` = 强制重编工具链
3. 跑完后在 **Releases** 里下载 `sysupgrade.itb` / `-recovery.itb`，或在本轮 Actions 页面底部下载 Artifacts

### 想单独先把工具链编好

1. Actions 页面左侧选 **Toolchain Builder**
2. 点 **Run workflow**（在默认分支 `main` 上运行，缓存可被全仓库所有分支共享）：
   - **source / branch**：与固件构建保持一致（`branch` 保持 `auto` 即可按 `source` 自动匹配）
   - **soc**：`rtl9617c`
   - **force_rebuild**：`false`（默认）= 已有缓存则跳过；`true` = 强制重编
3. 编完缓存就存好了，之后跑 **RTL9617C OpenWrt Builder** 会自动命中

---

## 支持机型表

均采用 `rtl9617c/generic` + `PER_DEVICE_ROOTFS=y`，构建系统会按机型自动合入 `target/linux/rtl9617c/image/Makefile` 中定义的专属驱动包：

| `profile` | 型号 | 硬件与专属包说明 |
|---|---|---|
| `youhua_pt1500_h10_2p5g` | 友华 Youhua PT1500-H10 (2.5G) | 10G PON + 2.5G 口 + **原生 ARM64 FXS 电话口**（自动并入 `kmod-rtl9617c-fxs`、`rtl9617c-fxs-tools`、`luci-app-rtl9617c-fxs` 及中文包） |
| `youhua_pt1500_h01_2p5g` | 友华 Youhua PT1500-H01 (2.5G) | 10G PON + 2.5G 口，无电话口精简版 |
| `youhua_pt1570_h10_cu_2p5g` | 友华 Youhua PT1570-H10-CU (2.5G) | 10G PON + 2.5G 口 + **Wi-Fi 6 WFO 硬件加速**（自动并入 `wpad-mbedtls`、`kmod-rtw89-8852ce`、`kmod-rtw89-8192xbe`、`kmod-rtl9617c-wfo`） |
| `tianyi_tyfza1_2p5g` | 天邑 Tianyi TYFZA1 (2.5G) | 10G PON + 2.5G 口 + **Wi-Fi 6 WFO 硬件加速** + **原生 ARM64 FXS 电话口与 H.248 语音网关**（通用配置启用 `kmod-rtl9617c-fxs`、`rtl9617c-fxs-tools`、`luci-app-rtl9617c-fxs`、`rtl9617c-fxs-h248` 及中文包；与复古 56k 拨号包互斥） |
| `youhua_pt1570_r10_4ge` | 友华 Youhua PT1570-R10 (4GE) | 10G PON + 4 个千兆网口 + **Wi-Fi 6 WFO 硬件加速**，无电话口 |
| `tianyi_tyfza1_4ge`（仅 ImmortalWrt） | 天邑 Tianyi TYFZA1 (4GE) | 4GE 版 TYFZA1，Wi-Fi 6 WFO + FXS/H.248；**仅 ImmortalWrt 源码支持** |
| `tianyi_tyfza1_2p5g_asic`（仅 ImmortalWrt） | 天邑 Tianyi TYFZA1 (2.5G ASIC) | ASIC 版 TYFZA1，Wi-Fi 6 WFO + FXS/H.248；**仅 ImmortalWrt 源码支持** |
| `tianyi_tyfza1_4ge_asic`（仅 ImmortalWrt） | 天邑 Tianyi TYFZA1 (4GE ASIC) | 4GE ASIC 版 TYFZA1，Wi-Fi 6 WFO + FXS/H.248；**仅 ImmortalWrt 源码支持** |
| `all` | 以上全部机型 | 一次编译所选源码支持的全部 RTL9617C 机型 |

---

## 内置能力与插件

### RTL9617C 原生硬件栈（来自主仓与 `feeds/rtl9617c`）

- **10G-PON 原生协议栈**：`rtl9617c-pon-control`（C11 + Rust OMCI/OAM）+ `luci-app-rtl9617c-pon`（光功率 DDMI 遥测、LOID/SN 认证、CPU 调频、IPTV & 组播页）
- **双核 800 MHz PE0/PE1 协处理器卸载**：`rtl9617c-pe-offload` + `luci-app-rtl9617c-pe`（FQ-CoDel / IPSec ESP / SRv6 / IPTV 组播硬件直发 / 闲时自动关钟省电）
- **智能硬件流控与首包 DPI（v2）**：`luci-app-rtl9617c-qos-v2`（TLS/QUIC SNI 首包识别、8-VoQ 硬件队列、POL2 硬件限速与流量审计；与 v1 `luci-app-rtl9617c-qos` 互斥）
- **硬件转发与网络基础**：L2/L3 FE 流表卸载（`kmod-nf-flow`、`kmod-nft-offload`、`kmod-nf-conntrack-bridge`、`kmod-nft-tproxy`）、`kmod-wireguard`、`kmod-tcp-bbr`、`kmod-sched-cake`
- **首页增强**：编译期自动执行 `feeds/rtl9617c/apply-luci-patches.sh`，在 LuCI 首页展示 SoC 温度与 TRNG 硬件熵源

---

## 关联仓库

- [jsntit/Actions-OpenWrt-Pon](https://github.com/jsntit/Actions-OpenWrt-Pon) —— Airoha AN7581 / AN7583（`pbs05/ponwrt`）独立编译仓库

## 致谢

- [lyq1996/rtl9617c-openwrt](https://github.com/lyq1996/rtl9617c-openwrt) —— RTL9617C 原生 Linux 6.18 OpenWrt 主树
- [crysister/rtl9617c-packages](https://github.com/crysister/rtl9617c-packages) —— RTL9617C 全栈硬件卸载、PON/PE/QoS-v2/FXS（含 H.248 语音网关）/WFO/FTTR 软件包源
- [LazuliKao/openwrt-fttr](https://github.com/LazuliKao/openwrt-fttr/tree/main) —— TYFZA1 Rust FTTR 后端 + Cane 2.5G FPGA 驱动（`main`，TYFZA1 优化已合入）
- [crysister/luci-app-rtl9617c-fttr](https://github.com/crysister/luci-app-rtl9617c-fttr/tree/package) —— 配套 FTTR LuCI 控制中心
- [P3TERX/Actions-OpenWrt](https://github.com/P3TERX/Actions-OpenWrt) —— GitHub Actions workflow 模板

## License

[MIT](./LICENSE)
