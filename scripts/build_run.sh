#!/bin/sh
# .run 和 .ipk 共用同一个归档。opkg 固件交给包管理器，apk 固件只解出数据文件。
# 用法: sh scripts/build_run.sh [输出目录]
set -e
SCRIPT_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
PKG_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
OUT_DIR="${1:-$PKG_DIR/dist}"
case "$OUT_DIR" in
	/*) ;;
	*) OUT_DIR="$PKG_DIR/$OUT_DIR" ;;
esac
mkdir -p "$OUT_DIR"
PKG_VERSION=$(tr -d '[:space:]' < "$PKG_DIR/VERSION")
STAGING=$(mktemp -d)
trap 'rm -rf "$STAGING"' EXIT
IPK="${2:-}"
if [ -z "$IPK" ]; then
	sh "$SCRIPT_DIR/build_ipk.sh" "$STAGING" --ipk-only
	IPK="$STAGING/luci-app-openclaw_${PKG_VERSION}-1_all.ipk"
fi
if command -v sha256sum >/dev/null 2>&1; then
	SHA=$(sha256sum "$IPK" | awk '{print $1}')
else
	SHA=$(shasum -a 256 "$IPK" | awk '{print $1}')
fi
[ "${#SHA}" -eq 64 ] || { echo "无法计算安装包校验值"; exit 1; }

cat > "$STAGING/header" <<'INSTALLER'
#!/bin/sh
set -e
export PATH="/usr/sbin:/usr/bin:/sbin:/bin:$PATH"
echo "luci-app-openclaw v__PKG_VERSION__ 安装程序"
[ -f /etc/openwrt_release ] || { echo "此安装包仅适用于 OpenWrt 系统及兼容固件。"; exit 1; }
case "$(uname -m)" in
	x86_64|aarch64) ;;
	*) echo "仅支持 x86_64 和 aarch64。"; exit 1 ;;
esac

# 先检查内嵌归档。下载被截断时，不补装依赖，也不覆盖系统文件。
ARCHIVE=$(awk '/^__ARCHIVE_BELOW__$/ {print NR + 1; exit}' "$0")
[ -n "$ARCHIVE" ] || { echo "安装包缺少归档。"; exit 1; }
WORK=$(mktemp -d /tmp/openclaw-install.XXXXXX)
trap 'rm -f "$WORK/plugin.ipk" "$WORK/data.tar.gz"; rmdir "$WORK" 2>/dev/null || true' EXIT
IPK="$WORK/plugin.ipk"
tail -n +"$ARCHIVE" "$0" > "$IPK"
if command -v sha256sum >/dev/null 2>&1; then
	SHA=$(sha256sum "$IPK" | awk '{print $1}')
elif command -v openssl >/dev/null 2>&1; then
	SHA=$(openssl dgst -sha256 "$IPK" | awk '{print $NF}')
else
	echo "缺少 sha256sum 或 openssl，无法校验安装包。"
	exit 1
fi
[ "$SHA" = "__PAYLOAD_SHA256__" ] || { echo "安装包校验失败，请重新下载。"; exit 1; }

INSTALLER
cat "$PKG_DIR/root/usr/libexec/openclaw-packages.sh" >> "$STAGING/header"
cat >> "$STAGING/header" <<'INSTALLER'

OC_PM=$(oc_package_manager) || exit 1
if ! oc_install_packages luci-compat luci-base curl openssl-util script-utils tar libstdcpp6; then
	echo "系统依赖未就绪，已取消安装。请检查软件源和剩余空间后重试。"
	exit 1
fi

if [ "$OC_PM" = opkg ]; then
	# 让 opkg 处理包锁、版本、配置和卸载清单，绝不手工改写 status。
	opkg install "$IPK" || { echo "opkg 安装失败。"; exit 1; }
else
	# apk 不能安装 .ipk。GNU tar 已在依赖检查中确认，保留原配置与系统目录权限。
	echo "使用 apk 管理依赖，.run 直接安装插件文件。"
	tar -xOzf "$IPK" data.tar.gz > "$WORK/data.tar.gz"
	if [ -f /etc/config/openclaw ]; then
		tar --no-overwrite-dir --exclude='./etc/config/openclaw' -xzf "$WORK/data.tar.gz" -C /
	else
		tar --no-overwrite-dir -xzf "$WORK/data.tar.gz" -C /
	fi
	( . /etc/uci-defaults/99-openclaw ) || { echo "初始化失败，请检查配置和存储空间。"; exit 1; }
	rm -f /etc/uci-defaults/99-openclaw
	rm -f /tmp/luci-indexcache /tmp/luci-modulecache/* /tmp/luci-indexcache.*.json 2>/dev/null || true
	# 只重载本插件的配置终端。不能按命令行子串查找 PID。
	PTY_PID=$(cat /var/run/openclaw-pty.pid 2>/dev/null || true)
	case "$PTY_PID" in ''|*[!0-9]*|0|1) PTY_PID="" ;; esac
	if [ -n "$PTY_PID" ] && [ -r "/proc/$PTY_PID/cmdline" ] &&
		[ "$(tr '\0' '\n' < "/proc/$PTY_PID/cmdline" | sed -n '2p')" = /usr/share/openclaw/web-pty.js ]; then
		kill "$PTY_PID" 2>/dev/null || true
	fi
fi
if [ "$(cat /usr/share/openclaw/VERSION 2>/dev/null)" != "__PKG_VERSION__" ]; then
	echo "安装后的版本与安装包不一致，请检查软件包管理器输出。"
	exit 1
fi
echo "✅ 插件 v__PKG_VERSION__ 安装完成。请刷新 LuCI 页面。"
echo "首次使用时，请在「服务 → OpenClaw」中安装运行环境。"
exit 0
__ARCHIVE_BELOW__
INSTALLER

RUN_FILE="$OUT_DIR/luci-app-openclaw_${PKG_VERSION}.run"
sed -e "s|__PKG_VERSION__|$PKG_VERSION|g" -e "s|__PAYLOAD_SHA256__|$SHA|g" "$STAGING/header" > "$RUN_FILE"
cat "$IPK" >> "$RUN_FILE"
chmod +x "$RUN_FILE"
echo "输出文件: $RUN_FILE"
