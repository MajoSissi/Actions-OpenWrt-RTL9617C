# Actions-OpenWrt-RTL9617C

用 GitHub Actions 编译 **Realtek RTL9617C（Taurus）** 10G-PON 光猫的原生 OpenWrt 固件（Linux 6.18）。

源码、feeds 与机型定义来自上游 [`lyq1996/rtl9617c-openwrt`](https://github.com/lyq1996/rtl9617c-openwrt)（默认分支 `refactor`，已内置 [`crysister/rtl9617c-packages`](https://github.com/crysister/rtl9617c-packages) 聚合源），同时兼容切换至 [`crysister/rtl9617c-immortalwrt`](https://github.com/crysister/rtl9617c-immortalwrt)。本仓库在保留 RTL9617C 全套原生硬件卸载的基础上，内置常用插件组合与 IPTV 列表定制，并与 Airoha AN758x 仓库（[`jsntit/Actions-OpenWrt-Pon`](https://github.com/jsntit/Actions-OpenWrt-Pon)）完全解耦，独立享有 10 GB Actions 缓存与独立 Release 管理。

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
