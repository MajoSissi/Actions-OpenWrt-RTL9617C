#!/bin/bash
#
# 基于 P3TERX/Actions-OpenWrt 模板改造
# File name: diy-part1.sh
# Description: RTL9617C OpenWrt DIY script part 1（在 feeds update 之前运行，cwd = openwrt 根目录）
#
# 本仓库（Actions-OpenWrt-RTL9617C）用途：
#   把 lyq1996/rtl9617c-openwrt（默认 refactor 分支）编成固件，内置常用插件组合：
#     - RTL9617C 全套原生 PON / PE / QoS-v2 / FXS / WFO（来自 feeds/rtl9617c）
#

set -o pipefail

echo "=========================================="
echo "拉取可选插件 (diy-part1.sh - RTL9617C)"
echo "=========================================="

# 修复 crysister/rtl9617c-immortalwrt 上游 image/Makefile 中的包名拼写错误：
# net/conntrack-tools 只产出 conntrack / conntrackd，没有名为 conntrack-tools 的包，
# 在 PER_DEVICE_ROOTFS=y 下会导致最后 apk 组装 rootfs 报 "conntrack-tools (no such package)"。
# 上游 2026-12-22 把 target/linux/rtl9617c 改名为 target/linux/taurus，两棵树都兼容
IMG_MK="target/linux/taurus/image/Makefile"
[ -f "$IMG_MK" ] || IMG_MK="target/linux/rtl9617c/image/Makefile"
if [ -f "$IMG_MK" ] && grep -qw 'conntrack-tools' "$IMG_MK"; then
  sed -i 's/\bconntrack-tools\b/conntrack/g' "$IMG_MK"
  echo "✅ 已修正 $IMG_MK 中的 conntrack-tools -> conntrack"
fi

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

# clone_dir <url> <dest> [-b <branch>] <subdir>
#   只取仓库中的某个子目录到本地 <dest>（sparse-checkout，不拉整仓历史/大文件）。
#   <subdir> 以仓库根目录为基准，可写 "/luci-app-run" 或 "luci-app-run"。
#   例：clone_dir https://github.com/wukongdaily/luci-app-run.git \
#                "$PKG_DIR/luci-app-run" -b master "/luci-app-run"
clone_dir() {
  local url="" dest="" br="" sub=""
  while [ $# -gt 0 ]; do
    case "$1" in
      -b|--branch) br="$2"; shift 2 ;;
      -*) echo "::error::clone_dir 未知参数: $1"; return 1 ;;
      *)
        if [ -z "$url" ]; then url="$1"
        elif [ -z "$dest" ]; then dest="$1"
        elif [ -z "$sub" ]; then sub="$1"
        else echo "::error::clone_dir 参数过多: $1"; return 1
        fi
        shift ;;
    esac
  done
  local sub_rel="${sub#/}"; sub_rel="${sub_rel%/}"
  if [ -z "$url" ] || [ -z "$dest" ] || [ -z "$sub_rel" ]; then
    echo "::error::用法: clone_dir <url> <dest> [-b <branch>] <subdir>"
    return 1
  fi

  if [ -d "$dest" ]; then
    echo "已存在，跳过: $dest"
    return 0
  fi

  local tmp log rc=0 ok=0
  tmp="$(mktemp -d)" || return 1
  log="$tmp/clone.log"
  echo "--- git clone (sparse) $url${br:+ [$br]} /$sub_rel -> $dest ---"

  # 注意：不要把 git clone 输出接管道，否则 $? 变成 tail 的退出码。
  if [ -n "$br" ]; then
    git clone --depth 1 --filter=blob:none --sparse -b "$br" "$url" "$tmp/repo" >"$log" 2>&1
  else
    git clone --depth 1 --filter=blob:none --sparse "$url" "$tmp/repo" >"$log" 2>&1
  fi
  rc=$?
  tail -3 "$log" 2>/dev/null

  # 老版本 git 不支持 --filter/--sparse 时退回普通浅克隆（仍只拷出需要的子目录）
  if [ "$rc" -ne 0 ]; then
    echo "--- 稀疏克隆失败（rc=$rc），退回普通浅克隆 ---"
    rm -rf "$tmp/repo"
    if [ -n "$br" ]; then
      git clone --depth 1 -b "$br" "$url" "$tmp/repo" >"$log" 2>&1
    else
      git clone --depth 1 "$url" "$tmp/repo" >"$log" 2>&1
    fi
    rc=$?
    tail -3 "$log" 2>/dev/null
  fi

  if [ "$rc" -eq 0 ]; then
    # --filter 克隆默认已 sparse；普通克隆时该命令也会顺便裁掉其它文件
    git -C "$tmp/repo" sparse-checkout set "$sub_rel" >>"$log" 2>&1
    tail -3 "$log" 2>/dev/null
    if [ -d "$tmp/repo/$sub_rel" ]; then
      mkdir -p "$(dirname "$dest")"
      mv "$tmp/repo/$sub_rel" "$dest"
      ok=1
    fi
  fi
  rm -rf "$tmp"

  if [ "$ok" = "1" ]; then
    echo "✅ 已提取子目录: $sub_rel -> $dest"
    return 0
  fi
  echo "::error::clone_dir 失败: $url ($sub_rel)"
  return 1
}

# ---------------------------------------------------------
# FTTR feeds（设备：天邑 TYFZA1 / RTL9617C）
#
# 1) fengUi/PonWRT-TYFZA1-FTTR：只保留 tyfza1-fttr-olt（当前默认关闭，
#    留着方便切换）。它与下面两个包都会装 luci-app-fttr.json，不能同时开；
#    其余 4 个目录要么不是独立 OpenWrt 包，要么与新 feed 同名，全部清掉。
# 2) LazuliKao/openwrt-fttr @ feat/tianyi-tyfza1：Rust 后端 + TYFZA1 FPGA 驱动
# 3) crysister/luci-app-rtl9617c-fttr @ package：配套 LuCI 控制中心
# 这两个分支正是 crysister/rtl9617c-packages 里的子模块指向版本。
# ---------------------------------------------------------
FTTR_FEED="${GITHUB_WORKSPACE:-$PWD}/fttr-feed"
if [ ! -d "$FTTR_FEED" ]; then
  if ! clone https://github.com/fengUi/PonWRT-TYFZA1-FTTR.git "$FTTR_FEED" main; then
    echo "::error::FTTR feed 源码拉取失败"
    exit 1
  fi
fi
if [ -d "$FTTR_FEED/fttr" ]; then
  rm -rf "$FTTR_FEED/fttr/luci-app-fttr-src" \
         "$FTTR_FEED/fttr/tyfza1-fttr-ni" \
         "$FTTR_FEED/fttr/luci-app-fttr" \
         "$FTTR_FEED/fttr/openwrt-fttr"
  if ! grep -q 'src-link fttr ' feeds.conf.default; then
    echo "src-link fttr $FTTR_FEED/fttr" >> feeds.conf.default
    echo "✅ 已追加 FTTR feed: $FTTR_FEED/fttr"
  fi
  echo "   FTTR 可用包: $(find "$FTTR_FEED/fttr" -mindepth 1 -maxdepth 1 -type d -printf '%f ' 2>/dev/null)"
else
  echo "::error::$FTTR_FEED/fttr 不存在，FTTR feed 未添加"
  exit 1
fi

FTTR_CORE_FEED="${GITHUB_WORKSPACE:-$PWD}/fttr_core-feed"
# 上游 rtl9617c-packages 已把 openwrt-fttr 子模块分支从 feat/tianyi-tyfza1
# 切到 main（TYFZA1 优化已合入 main 并带安全加固），这里跟随保持一致。
if ! clone https://github.com/LazuliKao/openwrt-fttr.git "$FTTR_CORE_FEED" main; then
  echo "::error::openwrt-fttr (main) 拉取失败"
  exit 1
fi
if [ -f "$FTTR_CORE_FEED/fttr/Makefile" ] && [ -f "$FTTR_CORE_FEED/tyfza1-cane-fpga/Makefile" ]; then
  if ! grep -q 'src-link fttr_core ' feeds.conf.default; then
    echo "src-link fttr_core $FTTR_CORE_FEED" >> feeds.conf.default
    echo "✅ 已追加 FTTR core feed: $FTTR_CORE_FEED"
  fi
else
  echo "::error::openwrt-fttr 缺少 fttr/Makefile 或 tyfza1-cane-fpga/Makefile"
  exit 1
fi

FTTR_LUCI_FEED="${GITHUB_WORKSPACE:-$PWD}/fttr_luci-feed"
if ! clone https://github.com/crysister/luci-app-rtl9617c-fttr.git "$FTTR_LUCI_FEED" package; then
  echo "::error::luci-app-rtl9617c-fttr (package) 拉取失败"
  exit 1
fi
if [ -f "$FTTR_LUCI_FEED/Makefile" ]; then
  if ! grep -q 'src-link fttr_luci ' feeds.conf.default; then
    echo "src-link fttr_luci $FTTR_LUCI_FEED" >> feeds.conf.default
    echo "✅ 已追加 FTTR LuCI feed: $FTTR_LUCI_FEED"
  fi
else
  echo "::error::$FTTR_LUCI_FEED/Makefile 不存在"
  exit 1
fi

# ---------------------------------------------------------
# 插件开关
# ---------------------------------------------------------
ADD_THEME_AURORA=true       # Aurora 主题（eamonxg/luci-theme-aurora）
ADD_LUCI_APP_RUN=true       # luci-app-run（wukongdaily/luci-app-run，上传并运行 .run/.sh/.ipk/.apk）

# ---------------------------------------------------------
# Theme Aurora
# ---------------------------------------------------------
if [ "$ADD_THEME_AURORA" = "true" ]; then
  clone https://github.com/eamonxg/luci-theme-aurora "$PKG_DIR/luci-theme-aurora" master
  clone https://github.com/eamonxg/luci-app-aurora-config.git "$PKG_DIR/luci-app-aurora-config" master
fi

# ---------------------------------------------------------
# luci-app-run
# 包体在仓库子目录 luci-app-run/ 下，用 clone_dir 只取该目录。
# 依赖 luci.mk（feeds/luci 提供），所以必须在 feeds update 之后才会被识别。
# ---------------------------------------------------------
if [ "$ADD_LUCI_APP_RUN" = "true" ]; then
  clone_dir https://github.com/wukongdaily/luci-app-run.git "$PKG_DIR/luci-app-run" -b master "/luci-app-run"
fi

echo "=========================================="
echo "diy-part1.sh 完成"
echo "=========================================="
