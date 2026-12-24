#!/bin/bash
#
# 基于 P3TERX/Actions-OpenWrt 模板改造
# File name: diy-part2.sh
# Description: RTL9617C OpenWrt DIY script part 2（在 .config 加载之后运行，cwd = openwrt 根目录）
#
#   1) 时区 Asia/Shanghai (CST-8)
#
# 本仓库原则：**除下面这两项，其余全部保持 ponwrt 上游默认**。
#   - 不改默认 LAN 地址（上游 192.168.1.1）
#   - 不改主机名（上游 OpenWrt）
#   - 不改主题（ponwrt 用 ImmortalWrt 的 luci feeds，默认已是 argon）
#   - 不加固件版本后缀（保持上游 DISTRIB_DESCRIPTION 原样）
#
# 想改其中任何一项时，在对应位置显式加回改写逻辑即可。

# set -euo pipefail

# echo "=========================================="
# echo "默认值定制：时区 (diy-part2.sh)"
# echo "=========================================="

# ---------------------------------------------------------
# 1. 修改 config_generate 的默认值（首次开机生成的 /etc/config/system）
#   只动时区，LAN / 主机名等保持上游。
# ---------------------------------------------------------
# CFG="package/base-files/files/bin/config_generate"

# if [ -f "$CFG" ]; then
#   sed -i "s/option timezone.*/option timezone 'CST-8'/" "$CFG"
#   sed -i "s/option zonename.*/option zonename 'Asia\/Shanghai'/" "$CFG"
#   echo "✅ config_generate 默认时区 -> CST-8 / Asia/Shanghai"
# else
#   echo "::warning::未找到 $CFG，跳过默认值修改"
# fi

# ---------------------------------------------------------
# 2. 修改默认 LuCI 主题为 aurora
# ---------------------------------------------------------
# # 2.1 替换 LuCI collections 中的默认主题依赖（ImmortalWrt 默认为 argon）
# find ./feeds/luci/collections/ -type f -name "Makefile" -exec \
#   sed -i 's/luci-theme-argon/luci-theme-aurora/g; s/luci-theme-bootstrap/luci-theme-aurora/g' {} +
# echo "✅ LuCI collections 默认主题依赖 -> luci-theme-aurora"

# # 2.2 写入首次开机 uci-defaults 兜底脚本（99- 编号确保最后执行，不被其他主题脚本覆盖）
# mkdir -p files/etc/uci-defaults
# cat << 'EOF' > files/etc/uci-defaults/99-default-theme-aurora
# #!/bin/sh
# if [ -d /www/luci-static/aurora ]; then
#   uci set luci.main.mediaurlbase='/luci-static/aurora'
#   uci commit luci
# fi
# exit 0
# EOF
# chmod +x files/etc/uci-defaults/99-default-theme-aurora
# echo "✅ 已添加首次开机默认主题脚本 -> /luci-static/aurora"

# echo "=========================================="
# echo "diy-part2.sh 完成"
# echo "=========================================="
