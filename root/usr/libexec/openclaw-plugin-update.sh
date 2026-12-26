#!/bin/sh
# LuCI 后台插件升级。下载和校验在同一临时目录完成，只有发布资产的摘要匹配才执行。
set -eu
version="${1:-}"
case "$version" in ''|*[!0-9.]*) echo "无效的插件版本号"; exit 2 ;; esac
printf '%s\n' "$version" | grep -Eq '^[0-9]+\.[0-9]+\.[0-9]+$' || { echo "无效的插件版本号"; exit 2; }
repo="10000ge10000/luci-app-openclaw"
file="luci-app-openclaw_${version}.run"
url="https://github.com/$repo/releases/download/v$version/$file"
work=$(mktemp -d /tmp/openclaw-update.XXXXXX) || exit 1
trap 'rm -f "$work/release.json" "$work/$file"; rmdir "$work" 2>/dev/null || true' EXIT
trap 'exit 1' INT TERM HUP

fetch() {
	curl -fsSL --proto '=https' --proto-redir '=https' --connect-timeout 12 --max-time "$1" --max-filesize 8388608 -o "$2" "$3"
}
echo "正在核对插件 v$version 的发布信息..."
if ! fetch 30 "$work/release.json" "https://api.github.com/repos/$repo/releases/tags/v$version"; then
	echo "无法查询 GitHub 发布信息，已取消升级。请检查网络或手动下载：$url"
	exit 1
fi
tag=$(jsonfilter -i "$work/release.json" -e '@.tag_name' 2>/dev/null || true)
digest=$(jsonfilter -i "$work/release.json" -e "@.assets[@.name=\"$file\"].digest" 2>/dev/null || true)
if [ "$tag" != "v$version" ] || [ "${#digest}" != 71 ] || ! printf '%s\n' "$digest" | grep -Eq '^sha256:[a-f0-9]{64}$'; then
	echo "缺少匹配的正式发布包或 SHA256 摘要，已取消升级。"
	exit 1
fi
echo "正在下载 $file ..."
if ! fetch 120 "$work/$file" "$url"; then
	echo "下载失败，请检查网络或手动下载：$url"
	exit 1
fi
if command -v sha256sum >/dev/null 2>&1; then
	actual=$(sha256sum "$work/$file" | awk '{print $1}')
else
	actual=$(openssl dgst -sha256 "$work/$file" | awk '{print $NF}')
fi
if [ "$digest" != "sha256:$actual" ]; then
	echo "插件 SHA256 与发布记录不一致。文件已丢弃，原插件未改动。"
	exit 1
fi
echo "插件 SHA256 校验通过，正在安装..."
sh "$work/$file" || { rc=$?; echo "安装执行失败 (退出码 $rc)"; exit "$rc"; }
[ "$(cat /usr/share/openclaw/VERSION 2>/dev/null)" = "$version" ] || { echo "升级后版本核对失败"; exit 1; }
echo "插件升级完成，请刷新浏览器页面。"
