#!/bin/bash
# 用法: gen-release-body.sh <版本号> <CHANGELOG路径> <输出目录>
# 为指定版本生成 GitHub Release body markdown 文件
set -e

VER="$1"
CHANGELOG_FILE="$2"
OUT_DIR="$3"

if [ -z "$VER" ] || [ -z "$CHANGELOG_FILE" ] || [ -z "$OUT_DIR" ]; then
  echo "用法: $0 <版本号> <CHANGELOG路径> <输出目录>"
  exit 1
fi

mkdir -p "$OUT_DIR"

# 提取该版本的 changelog
CONTENT=$(awk -v ver="[$VER]" '$1 == "##" {if (found) exit; found = ($2 == ver); next} found {print}' "$CHANGELOG_FILE")
if [ -z "$CONTENT" ]; then
  echo "更新日志缺少 $VER" >&2
  exit 1
fi

# 写入文件
{
  printf '%s\n' "$CONTENT"
  echo ""
  echo "---"
  echo ""
  echo '**安装管理插件**'
  echo ''
  echo '下载对应文件和 `SHA256SUMS`，核对校验值后，在路由器上按固件类型任选一种方式安装。'
  echo ''
  echo '```sh'
  echo '# opkg 或 apk 固件可使用 .run，按需联网补齐依赖'
  echo "sh luci-app-openclaw_${VER}.run"
  echo ''
  echo '# 已装好依赖的 opkg 固件也可直接安装 .ipk'
  echo "opkg install luci-app-openclaw_${VER}-1_all.ipk"
  echo '```'
  echo ''
  echo '首次使用请在 LuCI「服务 → OpenClaw」安装运行环境。单独更新插件会保留现有 Node.js 和 OpenClaw 核心。'
  echo ''
  echo '[使用文档](https://github.com/10000ge10000/luci-app-openclaw#readme) · [问题反馈](https://github.com/10000ge10000/luci-app-openclaw/issues) · [B站](https://space.bilibili.com/59438380) · [博客](https://blog.910501.xyz/)'
} > "${OUT_DIR}/${VER}.md"

echo "✓ ${VER}.md ($(wc -l < "${OUT_DIR}/${VER}.md") 行)"
