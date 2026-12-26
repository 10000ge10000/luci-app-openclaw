#!/bin/sh
# ============================================================================
# 本地构建 .ipk 包 (无需 OpenWrt SDK)
# 用法: sh scripts/build_ipk.sh [output_dir]
# ============================================================================
set -e
umask 022
export COPYFILE_DISABLE=1

SCRIPT_DIR=$(cd "$(dirname "$0")" && pwd)
PKG_DIR=$(cd "$SCRIPT_DIR/.." && pwd)
OUT_DIR="${1:-$PKG_DIR/dist}"
# 确保 OUT_DIR 是绝对路径
case "$OUT_DIR" in
	/*) ;;
	*) OUT_DIR="$PKG_DIR/$OUT_DIR" ;;
esac
mkdir -p "$OUT_DIR"
PKG_NAME="luci-app-openclaw"
PKG_VERSION=$(cat "$PKG_DIR/VERSION" 2>/dev/null | tr -d '[:space:]' || echo "1.0.0")
PKG_RELEASE="1"

echo "=== 构建 ${PKG_NAME} .ipk 包 ==="

STAGING=$(mktemp -d)
trap "rm -rf '$STAGING'" EXIT

# ── 构建 data.tar.gz ──
DATA_DIR="$STAGING/data"
mkdir -p "$DATA_DIR"

# UCI config
mkdir -p "$DATA_DIR/etc/config"
cp "$PKG_DIR/root/etc/config/openclaw" "$DATA_DIR/etc/config/"

# UCI defaults
mkdir -p "$DATA_DIR/etc/uci-defaults"
cp "$PKG_DIR/root/etc/uci-defaults/99-openclaw" "$DATA_DIR/etc/uci-defaults/"

# init.d
mkdir -p "$DATA_DIR/etc/init.d"
cp "$PKG_DIR/root/etc/init.d/openclaw" "$DATA_DIR/etc/init.d/"

# profile.d (v1.0.16+: 全局环境变量)
mkdir -p "$DATA_DIR/etc/profile.d"
cp "$PKG_DIR/root/etc/profile.d/openclaw.sh" "$DATA_DIR/etc/profile.d/"

# bin
mkdir -p "$DATA_DIR/usr/bin"
cp "$PKG_DIR/root/usr/bin/openclaw-env" "$DATA_DIR/usr/bin/"

# shared shell helpers
mkdir -p "$DATA_DIR/usr/libexec"
cp "$PKG_DIR/root/usr/libexec/"*.sh "$DATA_DIR/usr/libexec/"

# LuCI controller
mkdir -p "$DATA_DIR/usr/lib/lua/luci/controller"
cp "$PKG_DIR/luasrc/controller/openclaw.lua" "$DATA_DIR/usr/lib/lua/luci/controller/"

# shared Lua helpers
mkdir -p "$DATA_DIR/usr/lib/lua/openclaw"
cp "$PKG_DIR/luasrc/openclaw/"*.lua "$DATA_DIR/usr/lib/lua/openclaw/"

# LuCI CBI
mkdir -p "$DATA_DIR/usr/lib/lua/luci/model/cbi/openclaw"
cp "$PKG_DIR/luasrc/model/cbi/openclaw/"*.lua "$DATA_DIR/usr/lib/lua/luci/model/cbi/openclaw/"

# LuCI views
mkdir -p "$DATA_DIR/usr/lib/lua/luci/view/openclaw"
cp "$PKG_DIR/luasrc/view/openclaw/"*.htm "$DATA_DIR/usr/lib/lua/luci/view/openclaw/"

# rpcd ACL
mkdir -p "$DATA_DIR/usr/share/rpcd/acl.d"
cp "$PKG_DIR/root/usr/share/rpcd/acl.d/"*.json "$DATA_DIR/usr/share/rpcd/acl.d/"

# oc-config assets
mkdir -p "$DATA_DIR/usr/share/openclaw"
cp "$PKG_DIR/VERSION" "$DATA_DIR/usr/share/openclaw/VERSION"
cp "$PKG_DIR/root/usr/share/openclaw/oc-config.sh" "$DATA_DIR/usr/share/openclaw/"
cp "$PKG_DIR/root/usr/share/openclaw/"*.js "$DATA_DIR/usr/share/openclaw/"
# 共享数据文件: *.js 通配不会带上 .json，必须逐个显式复制
# provider-catalog.json: Shell 与 JS 菜单共读的提供商目录; openclaw-compat.json: 通道与已验证版本
cp "$PKG_DIR/root/usr/share/openclaw/provider-catalog.json" "$DATA_DIR/usr/share/openclaw/"
cp "$PKG_DIR/root/usr/share/openclaw/openclaw-compat.json" "$DATA_DIR/usr/share/openclaw/"

# Web PTY UI
cp -r "$PKG_DIR/root/usr/share/openclaw/ui" "$DATA_DIR/usr/share/openclaw/"

# 共享盘可能把所有文件都显示成可执行。显式采用 SDK 的 INSTALL_BIN、
# INSTALL_DATA 和 INSTALL_CONF 权限，不继承宿主机权限或 umask。
find "$DATA_DIR" -type d -exec chmod 0755 {} +
find "$DATA_DIR" -type f -exec chmod 0644 {} +
chmod 0600 "$DATA_DIR/etc/config/openclaw"
chmod 0755 "$DATA_DIR/etc/uci-defaults/99-openclaw" "$DATA_DIR/etc/init.d/openclaw" \
	"$DATA_DIR/usr/bin/openclaw-env" "$DATA_DIR/usr/libexec/"*.sh \
	"$DATA_DIR/usr/share/openclaw/oc-config.sh" \
	"$DATA_DIR/usr/share/openclaw/oc-config-interactive.js" \
	"$DATA_DIR/usr/share/openclaw/openclaw-package-contract.js"

# 强制 data.tar.gz 内文件归属为 root:root，避免 GitHub runner / 本地构建用户
# 的 UID/GID 泄漏到用户机器（例如安装后出现 1001:1001）。
(cd "$DATA_DIR" && tar --owner=0 --group=0 --numeric-owner -czf "$STAGING/data.tar.gz" .)

# 与 OpenWrt scripts/ipkg-build 一致，Installed-Size 使用解压后的 tar 字节数。
INSTALLED_SIZE=$(gzip -dc "$STAGING/data.tar.gz" | wc -c | tr -d '[:space:]')
[ "$INSTALLED_SIZE" -gt 0 ] || exit 1

# ── 构建 control.tar.gz ──
CTRL_DIR="$STAGING/control"
mkdir -p "$CTRL_DIR"

cat > "$CTRL_DIR/control" << EOF
Package: ${PKG_NAME}
Version: ${PKG_VERSION}-${PKG_RELEASE}
Depends: luci-compat, luci-base, curl, openssl-util, script-utils, tar, libstdcpp6
Source: https://github.com/10000ge10000/luci-app-openclaw
SourceName: ${PKG_NAME}
License: GPL-3.0
Section: luci
SourceDateEpoch: $(date +%s)
Maintainer: 10000ge10000 <10000ge10000@users.noreply.github.com>
Architecture: all
Installed-Size: ${INSTALLED_SIZE}
Description: OpenClaw AI 网关 LuCI 管理插件
EOF

cat > "$CTRL_DIR/postinst" << 'EOF'
#!/bin/sh
[ -n "${IPKG_INSTROOT}" ] || {
	# opkg 已经保留用户配置，新默认值在 -opkg。不要用字段白名单重建：
	# 自定义路径、插件扩展选项、注释和含特殊字符的值都应原样保留。
	OLD_CONFIG="/etc/config/openclaw"
	NEW_CONFIG="/etc/config/openclaw-opkg"
	if [ -f "$NEW_CONFIG" ] && [ ! -e "$OLD_CONFIG" ]; then
		mv "$NEW_CONFIG" "$OLD_CONFIG" || exit 1
	fi
	[ ! -f "$OLD_CONFIG" ] || chmod 600 "$OLD_CONFIG" || exit 1
	if [ -f "$NEW_CONFIG" ] && [ -s "$OLD_CONFIG" ]; then
		BAK_FILE="/etc/config/openclaw.$(date +%Y%m%d%H%M%S).bak"
		cp "$OLD_CONFIG" "$BAK_FILE" || exit 1
		chmod 600 "$BAK_FILE" || exit 1
		echo "旧配置已备份到: $BAK_FILE"
		# 时间戳备份含 Token，每次安装多一份，只保留最近 5 份
		ls -1 /etc/config/openclaw.*.bak 2>/dev/null | grep -E '/openclaw\.[0-9]{14}\.bak$' | sort -r | tail -n +6 | while IFS= read -r old_bak; do
			rm -f "$old_bak"
		done
		
		# 保留 opkg 提供的默认配置供管理员对照。新选项在读取时使用默认值。
		echo "已保留原配置，新版默认配置位于 $NEW_CONFIG"
	fi

	# 执行 uci-defaults 初始化脚本
	if [ -f /etc/uci-defaults/99-openclaw ]; then
		( . /etc/uci-defaults/99-openclaw ) || exit 1
		rm -f /etc/uci-defaults/99-openclaw
	fi
	
	# 清理 LuCI 缓存
	rm -f /tmp/luci-indexcache /tmp/luci-modulecache/* /tmp/luci-indexcache.*.json 2>/dev/null

	# 双保险：确保系统侧文件保持 root:root，避免非 SDK 打包时构建机 UID/GID
	# 泄漏到目标机器。不要触碰 /opt/openclaw 运行数据。
	for p in \
		/etc/init.d/openclaw \
		/etc/profile.d/openclaw.sh \
		/usr/bin/openclaw-env \
		/usr/libexec/openclaw-*.sh \
		/usr/lib/lua/luci/controller/openclaw.lua \
		/usr/lib/lua/luci/model/cbi/openclaw \
		/usr/lib/lua/luci/view/openclaw \
		/usr/lib/lua/openclaw \
		/usr/share/openclaw \
		/usr/share/rpcd/acl.d/luci-app-openclaw.json
	do
		[ -e "$p" ] && chown -R root:root "$p" 2>/dev/null || true
	done

	# 升级/重装后修复已存在的 OpenClaw 运行数据权限。OpenClaw 2026.6.11
	# 会以 openclaw 用户安装和清理 managed npm generations，因此 npm/projects
	# 内的插件源码也必须保持 openclaw 可写。
	OPENCLAW_INSTALL_BASE="$(uci -q get openclaw.main.install_path 2>/dev/null || echo /opt)"
	if [ -r /usr/libexec/openclaw-paths.sh ]; then
		. /usr/libexec/openclaw-paths.sh
		oc_load_paths "$OPENCLAW_INSTALL_BASE" 2>/dev/null || true
	else
		OPENCLAW_INSTALL_BASE="${OPENCLAW_INSTALL_BASE%/}"
		OC_DATA="${OPENCLAW_INSTALL_BASE}/openclaw/data"
	fi
	if [ -n "${OC_DATA:-}" ] && [ -d "${OC_DATA}/.openclaw" ] && [ -x /usr/libexec/openclaw-permissions.sh ]; then
		/usr/libexec/openclaw-permissions.sh fix-state "${OC_DATA}/.openclaw" >/dev/null 2>&1 || true
	fi
	
	# 如果用户原本启用了 OpenClaw，opkg reinstall/upgrade 后恢复服务。
	if [ "$(uci -q get openclaw.main.enabled 2>/dev/null || echo 0)" = "1" ] && [ -x /etc/init.d/openclaw ]; then
		/etc/init.d/openclaw enable >/dev/null 2>&1 || true
		/etc/init.d/openclaw start >/dev/null 2>&1 || echo "插件已安装，服务启动失败，请运行 /etc/init.d/openclaw check_exec 检查环境。"
	fi
	
	exit 0
}
EOF
chmod +x "$CTRL_DIR/postinst"

cat > "$CTRL_DIR/prerm" << 'EOF'
#!/bin/sh
[ -n "${IPKG_INSTROOT}" ] || {
	# 升级前备份当前配置
	if [ -f /etc/config/openclaw ]; then
		(umask 077; cp /etc/config/openclaw /etc/config/openclaw.pre-upgrade.bak && chmod 600 /etc/config/openclaw.pre-upgrade.bak) || exit 1
	fi
}
EOF
chmod +x "$CTRL_DIR/prerm"

cat > "$CTRL_DIR/postrm" << 'EOF'
#!/bin/sh
[ -n "${IPKG_INSTROOT}" ] || {
	rm -f /tmp/luci-indexcache /tmp/luci-modulecache/* 2>/dev/null
	# 清理备份文件 (仅在完全卸载时)
	if [ "$1" = "0" ]; then
		rm -f /etc/config/openclaw.user.bak /etc/config/openclaw.pre-upgrade.bak 2>/dev/null
	fi
}
EOF
chmod +x "$CTRL_DIR/postrm"

cat > "$CTRL_DIR/conffiles" << 'EOF'
/etc/config/openclaw
EOF

(cd "$CTRL_DIR" && tar --owner=0 --group=0 --numeric-owner -czf "$STAGING/control.tar.gz" .)

# ── 组装 .ipk ──
mkdir -p "$OUT_DIR"
IPK_FILE="$OUT_DIR/${PKG_NAME}_${PKG_VERSION}-${PKG_RELEASE}_all.ipk"

echo "2.0" > "$STAGING/debian-binary"

# 清理旧文件
rm -f "$IPK_FILE"

# 组装 .ipk — OpenWrt opkg 使用 tar.gz 格式 (非 Debian 的 ar 格式)
(cd "$STAGING" && tar --owner=0 --group=0 --numeric-owner -czf "$IPK_FILE" debian-binary control.tar.gz data.tar.gz)

IPK_SIZE=$(wc -c < "$IPK_FILE" | tr -d ' ')
echo ""
echo "=== 构建完成 ==="
echo "输出文件: $IPK_FILE"
echo "文件大小: ${IPK_SIZE} bytes"
echo "安装大小: ${INSTALLED_SIZE} bytes"
echo ""
echo "安装方法: opkg install ${PKG_NAME}_${PKG_VERSION}-${PKG_RELEASE}_all.ipk"

if [ "${2:-}" != --ipk-only ]; then
	echo "=== 同步构建 .run 包 ==="
	sh "$SCRIPT_DIR/build_run.sh" "$OUT_DIR" "$IPK_FILE"
fi
