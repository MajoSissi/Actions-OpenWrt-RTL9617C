#!/bin/bash
#
# 基于 P3TERX/Actions-OpenWrt 模板改造
# File name: diy-part1.sh
# Description: RTL9617C OpenWrt DIY script part 1（在 feeds update 之前运行，cwd = openwrt 根目录）
#
# 本仓库（Actions-OpenWrt-RTL9617C）用途：
#   把 lyq1996/rtl9617c-openwrt（默认 refactor 分支）编成固件，内置常用插件组合：
#     - RTL9617C 全套原生 PON / PE / QoS-v2 / FXS / WFO（来自 feeds/rtl9617c）
#     - luci-app-frpc + frpc（官方 luci / packages feed）
#     - luci-app-zerotier（官方 OpenWrt luci 缺此包，从 immortalwrt/luci 稀疏拉取）+ zerotier（官方 packages feed）
#     - luci-app-homeproxy（官方 OpenWrt luci 缺此包，从 immortalwrt/homeproxy 拉取）+ sing-box（官方 packages feed）
#     - gecoosac + luci-app-gecoosac（laipeng668/luci-app-gecoosac）
#

set -o pipefail

echo "=========================================="
echo "拉取可选插件 (diy-part1.sh - RTL9617C)"
echo "=========================================="

# 修复 crysister/rtl9617c-immortalwrt 上游 image/Makefile 中的包名拼写错误：
# net/conntrack-tools 只产出 conntrack / conntrackd，没有名为 conntrack-tools 的包，
# 在 PER_DEVICE_ROOTFS=y 下会导致最后 apk 组装 rootfs 报 "conntrack-tools (no such package)"。
IMG_MK="target/linux/rtl9617c/image/Makefile"
if [ -f "$IMG_MK" ] && grep -qw 'conntrack-tools' "$IMG_MK"; then
  sed -i 's/\bconntrack-tools\b/conntrack/g' "$IMG_MK"
  echo "✅ 已修正 $IMG_MK 中的 conntrack-tools -> conntrack"
fi

# ---------------------------------------------------------
# iStore 插件（提供 luci-app-store）——直接放进源码树
# 说明：之前用 src-link feed 注入，但本源码树里 luci-app-store 始终进不了
#       defconfig（同名包占用的可能性很高）。改为把 4 个包直接拷贝进
#       package/custom/istore/，让 buildroot 自身扫描，确保包定义一定存在。
#       注意：不要再追加 src-link feed，否则会和这里的包重复定义。
# ---------------------------------------------------------
ISTORE_SRC="${GITHUB_WORKSPACE:-$PWD}/istore-feed"
if [ ! -f "$ISTORE_SRC/luci/luci-app-store/Makefile" ]; then
  echo "--- git clone istoreos/istore -> $ISTORE_SRC ---"
  rm -rf "$ISTORE_SRC"
  git clone --depth 1 -b main https://github.com/istoreos/istore.git "$ISTORE_SRC" 2>&1 | tail -3
fi
ISTORE_PKG_DIR="package/custom/istore"
mkdir -p "$ISTORE_PKG_DIR"
for p in luci-app-store luci-lib-taskd luci-lib-xterm taskd; do
  if [ ! -f "$ISTORE_SRC/luci/$p/Makefile" ]; then
    echo "::error::istore 缺少包目录: $p"
    exit 1
  fi
  rm -rf "$ISTORE_PKG_DIR/$p"
  cp -a "$ISTORE_SRC/luci/$p" "$ISTORE_PKG_DIR/$p"
done
# 关键修复：istore 上游用 LUCI_EXTRA_DEPENDS 写版本约束
#   luci-app-store: luci-lib-taskd (>=1.0.19)
#   luci-lib-taskd: taskd (>=1.0.3)
# ImmortalWrt 的 luci.mk 在 CONFIG_USE_APK=y（本构建默认开启）下会把
# EXTRA_DEPENDS 交给 FormatDepends 处理；该机制面向 ABI/内核版本，
# 对这种普通包版本约束处理有兼容问题，导致 defconfig 静默剔除 luci-app-store
# （日志表现：其它 100 个包全部生效，只有它 not set）。
# 这里把版本约束改成普通 DEPENDS：+luci-lib-taskd / +taskd 走标准 select，
# 版本本身仍满足（luci-lib-taskd 1.0.26、taskd 1.0.3）。
sed -i '/^LUCI_EXTRA_DEPENDS:=/d' \
  "$ISTORE_PKG_DIR/luci-app-store/Makefile" \
  "$ISTORE_PKG_DIR/luci-lib-taskd/Makefile"
echo "✅ 已移除 istore 的 LUCI_EXTRA_DEPENDS 版本约束"
grep -H "LUCI_DEPENDS\|LUCI_EXTRA_DEPENDS" \
  "$ISTORE_PKG_DIR/luci-app-store/Makefile" \
  "$ISTORE_PKG_DIR/luci-lib-taskd/Makefile" || true

PKG_DIR="package/custom"
mkdir -p "$PKG_DIR"

clone() {  # clone <url> <dir> [branch]
  local url="$1" dir="$2" br="$3"
  [ -d "$dir" ] && { echo "已存在，跳过: $dir"; return 0; }
  echo "--- git clone $url -> $dir ---"
  if [ -n "$br" ]; then
    git clone --depth 1 -b "$br" "$url" "$dir" 2>&1 | tail -3
  else
    git clone --depth 1 "$url" "$dir" 2>&1 | tail -3
  fi
  if [ -d "$dir" ]; then
    echo "✅ 克隆成功: $dir"
    return 0
  fi
  echo "::error::克隆失败: $url"
  return 1
}

# ---------------------------------------------------------
# 添加 FTTR 自定义 feed（fengUi/PonWRT-TYFZA1-FTTR 的 fttr/ 目录）
# 这些包在仓库子目录里，src-git 无法直接索引，所以用 src-link 指向
# 克隆下来的 fttr/ 目录。清掉两个不能作为独立 OpenWrt 包的目录：
#   luci-app-fttr-src   —— 内含同名 luci-app-fttr，会导致包定义重复
#   tyfza1-fttr-ni      —— 只有裸 kernel module Makefile，不是 OpenWrt 包
# ---------------------------------------------------------
FTTR_FEED="${GITHUB_WORKSPACE:-$PWD}/fttr-feed"
if [ ! -d "$FTTR_FEED" ]; then
  if ! clone https://github.com/fengUi/PonWRT-TYFZA1-FTTR.git "$FTTR_FEED" main; then
    echo "::error::FTTR feed 源码拉取失败"
    exit 1
  fi
fi
if [ -d "$FTTR_FEED/fttr" ]; then
  rm -rf "$FTTR_FEED/fttr/luci-app-fttr-src" "$FTTR_FEED/fttr/tyfza1-fttr-ni"
  if ! grep -q 'src-link fttr ' feeds.conf.default; then
    echo "src-link fttr $FTTR_FEED/fttr" >> feeds.conf.default
    echo "✅ 已追加 FTTR feed: $FTTR_FEED/fttr"
  fi
  echo "   FTTR 可用包: $(find "$FTTR_FEED/fttr" -mindepth 1 -maxdepth 1 -type d -printf '%f ' 2>/dev/null)"
else
  echo "::error::$FTTR_FEED/fttr 不存在，FTTR feed 未添加"
  exit 1
fi

# ---------------------------------------------------------
# 插件开关
# ---------------------------------------------------------
ADD_GECOOSAC=true       # gecoosac + luci-app-gecoosac：集客 AC 控制器（JS 增强版）
ADD_HOMEPROXY=true      # luci-app-homeproxy（若上游 feeds 已用 immortalwrt/luci 则自动跳过防撞车）
ADD_ZEROTIER_LUCI=true  # luci-app-zerotier（若上游 feeds 已用 immortalwrt/luci 则自动跳过防撞车）

ADD_PASSWALL2=false     # luci-app-passwall2
ADD_OPENCLASH=false     # luci-app-openclash ⚠ 依赖 Ruby/Rust，编译极慢
ADD_MOSDNS=false        # luci-app-mosdns
ADD_LUCKY=false         # luci-app-lucky（DDNS + socat）

USES_IMMORTAL_LUCI=false
if [ -f feeds.conf.default ] && grep -qi 'immortalwrt/luci' feeds.conf.default; then
  USES_IMMORTAL_LUCI=true
  echo "ℹ️ 检测到上游 feeds 使用 immortalwrt/luci（自带 homeproxy / zerotier LuCI）"
fi

# ---------------------------------------------------------
# homeproxy（immortalwrt/homeproxy：UI + 守护进程，依赖 +sing-box）
# Makefile 原生使用 include $(TOPDIR)/feeds/luci/luci.mk，可直接放 package/custom
# ---------------------------------------------------------
if [ "$ADD_HOMEPROXY" = "true" ]; then
  if [ "$USES_IMMORTAL_LUCI" = "true" ]; then
    echo "⏭️ 跳过 clone homeproxy（immortalwrt/luci feed 已自带，避免重名包冲突）"
  else
    if ! clone https://github.com/immortalwrt/homeproxy "$PKG_DIR/luci-app-homeproxy" master; then
      echo "::error::luci-app-homeproxy 拉取失败，后续 defconfig 会静默剔除该包"
      exit 1
    fi
    if [ ! -f "$PKG_DIR/luci-app-homeproxy/Makefile" ]; then
      echo "::error::$PKG_DIR/luci-app-homeproxy/Makefile 不存在，包无法被索引"
      exit 1
    fi
    rm -rf "$PKG_DIR/luci-app-homeproxy/.git"
    echo "✅ 已就绪: luci-app-homeproxy"
  fi
fi

# ---------------------------------------------------------
# luci-app-zerotier（官方 OpenWrt luci 无此包，从 immortalwrt/luci 稀疏拉取）
# ⚠ 必须将 Makefile 里的 `include ../../luci.mk` 改为 `include $(TOPDIR)/feeds/luci/luci.mk`
# ---------------------------------------------------------
if [ "$ADD_ZEROTIER_LUCI" = "true" ]; then
  if [ "$USES_IMMORTAL_LUCI" = "true" ]; then
    echo "⏭️ 跳过 clone luci-app-zerotier（immortalwrt/luci feed 已自带，避免重名包冲突）"
  else
    ZT_TMP="$(mktemp -d)/immortal-luci"
    echo "--- sparse clone immortalwrt/luci applications/luci-app-zerotier ---"
    if git clone --depth 1 --filter=blob:none --sparse -b master https://github.com/immortalwrt/luci "$ZT_TMP" 2>&1 | tail -3 \
       && git -C "$ZT_TMP" sparse-checkout set applications/luci-app-zerotier \
       && [ -f "$ZT_TMP/applications/luci-app-zerotier/Makefile" ]; then
      rm -rf "$PKG_DIR/luci-app-zerotier"
      cp -r "$ZT_TMP/applications/luci-app-zerotier" "$PKG_DIR/luci-app-zerotier"
      sed -i 's|include \.\./\.\./luci\.mk|include $(TOPDIR)/feeds/luci/luci.mk|' "$PKG_DIR/luci-app-zerotier/Makefile"
      if grep -q '\.\./\.\./luci\.mk' "$PKG_DIR/luci-app-zerotier/Makefile"; then
        echo "::error::luci-app-zerotier Makefile 里的 ../../luci.mk 替换失败"
        exit 1
      fi
      echo "✅ 已就绪: luci-app-zerotier（luci.mk 路径已修正）"
    else
      echo "::error::luci-app-zerotier 拉取失败"
      rm -rf "$ZT_TMP"
      exit 1
    fi
    rm -rf "$ZT_TMP"
  fi
fi

# ---------------------------------------------------------
# passwall2
# ---------------------------------------------------------
if [ "$ADD_PASSWALL2" = "true" ]; then
  clone https://github.com/Openwrt-Passwall/openwrt-passwall2 "$PKG_DIR/openwrt-passwall2" main
  clone https://github.com/xiaorouji/openwrt-passwall-packages "$PKG_DIR/openwrt-passwall-packages" main
fi

# ---------------------------------------------------------
# openclash
# ---------------------------------------------------------
if [ "$ADD_OPENCLASH" = "true" ]; then
  echo "::warning::OpenClash 会触发 Ruby/Rust 编译，耗时极长"
  clone https://github.com/vernesong/OpenClash "$PKG_DIR/OpenClash" master
  mv "$PKG_DIR/OpenClash/luci-app-openclash" "$PKG_DIR/luci-app-openclash" 2>/dev/null
  rm -rf "$PKG_DIR/OpenClash"
fi

# ---------------------------------------------------------
# mosdns
# ---------------------------------------------------------
if [ "$ADD_MOSDNS" = "true" ]; then
  MD_TMP="$(mktemp -d)/mosdns"
  if clone https://github.com/sbwml/luci-app-mosdns "$MD_TMP" v5 \
     && [ -f "$MD_TMP/luci-app-mosdns/Makefile" ]; then
    rm -rf "$PKG_DIR/luci-app-mosdns" "$PKG_DIR/geo2txt"
    cp -r "$MD_TMP/luci-app-mosdns" "$PKG_DIR/"
    if [ -f "$MD_TMP/geo2txt/Makefile" ]; then
      cp -r "$MD_TMP/geo2txt" "$PKG_DIR/"
      echo "✅ 已拷贝: geo2txt（luci-app-mosdns 依赖）"
    fi
    echo "✅ 已拷贝: luci-app-mosdns（本体用 feeds）"
  else
    echo "::error::luci-app-mosdns 拉取失败或结构变化"
  fi
  rm -rf "$MD_TMP"
fi

# --- lucky ---
if [ "$ADD_LUCKY" = "true" ]; then
  clone https://github.com/sirpdboy/luci-app-lucky "$PKG_DIR/luci-app-lucky" main
fi

# ---------------------------------------------------------
# gecoosac（集客 AC 控制器，laipeng668 的 JS 增强版）
# ---------------------------------------------------------
if [ "$ADD_GECOOSAC" = "true" ]; then
  GECO_TMP="$(mktemp -d)/gecoosac"
  if clone https://github.com/laipeng668/luci-app-gecoosac "$GECO_TMP" main \
     && [ -f "$GECO_TMP/gecoosac/Makefile" ] \
     && [ -f "$GECO_TMP/luci-app-gecoosac/Makefile" ] \
     && [ -f "$GECO_TMP/LICENSE" ]; then
    rm -rf "$PKG_DIR/gecoosac" "$PKG_DIR/luci-app-gecoosac"
    cp -r "$GECO_TMP/gecoosac" "$PKG_DIR/"
    cp -r "$GECO_TMP/luci-app-gecoosac" "$PKG_DIR/"

    cp -f "$GECO_TMP/LICENSE" "$PKG_DIR/gecoosac/LICENSE"
    sed -i 's|\.\./LICENSE|$(CURDIR)/LICENSE|' "$PKG_DIR/gecoosac/Makefile"
    if grep -q '\.\./LICENSE' "$PKG_DIR/gecoosac/Makefile"; then
      echo "::error::gecoosac Makefile 里的 ../LICENSE 没替换成功，上游结构可能变了"
      exit 1
    fi

    echo "   gecoosac 版本: $(grep -m1 '^PKG_VERSION' "$PKG_DIR/gecoosac/Makefile" 2>/dev/null)"
  else
    echo "::error::gecoosac 拉取失败或仓库结构变化（需要 gecoosac/ 与 luci-app-gecoosac/ 两个子目录）"
    exit 1
  fi
  rm -rf "$GECO_TMP"
fi

# ---------------------------------------------------------
# 校验：默认开启的插件必须拉到，否则 defconfig 会静默剔除
# ---------------------------------------------------------
if [ "$ADD_GECOOSAC" = "true" ]; then
  for d in gecoosac luci-app-gecoosac; do
    if [ ! -f "$PKG_DIR/$d/Makefile" ]; then
      echo "::error::$d 未拉到，config 里的 =y 会被 defconfig 剔除"
      exit 1
    fi
  done
fi

if [ "$USES_IMMORTAL_LUCI" != "true" ]; then
  if [ "$ADD_HOMEPROXY" = "true" ] && [ ! -f "$PKG_DIR/luci-app-homeproxy/Makefile" ]; then
    echo "::error::luci-app-homeproxy 未拉到"
    exit 1
  fi
  if [ "$ADD_ZEROTIER_LUCI" = "true" ] && [ ! -f "$PKG_DIR/luci-app-zerotier/Makefile" ]; then
    echo "::error::luci-app-zerotier 未拉到"
    exit 1
  fi
fi

echo "=========================================="
echo "diy-part1.sh 完成"
echo "=========================================="
