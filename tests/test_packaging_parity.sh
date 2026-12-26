#!/bin/sh
# 打包清单一致性契约。
#
# 背景: 本项目有三条打包路径，.run 直接封装 .ipk:
#   1. Makefile              — feeds / OpenWrt SDK 编译 (逐个 INSTALL_* 枚举)
#   2. scripts/build_ipk.sh  — 本地 .ipk 构建 (大量使用 cp *.js / *.sh 通配)
#   3. scripts/build_run.sh  — .run 自解压包构建 (复用 .ipk)
#
# 实测漂移: Makefile 只安装 oc-config.sh + web-pty.js，漏掉
# oc-config-interactive.js 与 oc-menu-engine.js。Release 的 .ipk/.run 正常，
# 但走 feeds/SDK 编译装出来的包缺这两个文件，此时 oc-config.sh 的
# can_use_interactive() 因 [ -f "$OC_INTERACTIVE" ] 失败而静默回落到传统菜单
# —— 用户看不到任何报错，只会觉得界面和教程不一致。
#
# 本测试对每个应打包的源文件，校验三条路径都会安装它。
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
REPO_ROOT=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
MK="$REPO_ROOT/Makefile"
IPK="$REPO_ROOT/scripts/build_ipk.sh"
RUN="$REPO_ROOT/scripts/build_run.sh"

fail() {
	echo "FAIL: $1" >&2
	exit 1
}

for f in "$MK" "$IPK" "$RUN"; do
	[ -f "$f" ] || fail "missing $f"
done

# 判断某条打包脚本是否会安装指定源文件。
# 命中方式二选一:
#   - 显式提到文件名
#   - 存在覆盖其目录 + 扩展名的通配 (如 root/usr/share/openclaw/"*.js)
covered() {
	_file="$1"   # 相对仓库根的路径, 如 root/usr/share/openclaw/oc-menu-engine.js
	_script="$2"

	_base=$(basename "$_file")
	_dir=$(dirname "$_file")
	_ext=$(printf '%s' "$_base" | sed -n 's/.*\.\([A-Za-z0-9][A-Za-z0-9]*\)$/\1/p')

	# 显式文件名
	if grep -Fq "$_base" "$_script"; then
		return 0
	fi
	# 目录通配: 匹配形如 <dir>/"*.ext 或 <dir>/*.ext
	if [ -n "$_ext" ] && grep -Fq "${_dir}/" "$_script" && grep -Fq "*.${_ext}" "$_script"; then
		# 进一步确认同一行里既有该目录又有该扩展通配
		if grep -F "${_dir}/" "$_script" | grep -Fq "*.${_ext}"; then
			return 0
		fi
	fi
	return 1
}

# ── 应打包的源文件集合 ──
# 只列运行时必需的文件; tests/ 与 docs/ 由 .gitattributes export-ignore 排除。
FILES=""
add_files() {
	for p in "$@"; do
		[ -e "$REPO_ROOT/$p" ] || continue
		FILES="$FILES $p"
	done
}

add_files root/etc/config/openclaw
add_files root/etc/uci-defaults/99-openclaw
add_files root/etc/init.d/openclaw
add_files root/etc/profile.d/openclaw.sh
add_files root/usr/bin/openclaw-env
for f in "$REPO_ROOT"/root/usr/libexec/*.sh; do
	[ -f "$f" ] && add_files "root/usr/libexec/$(basename "$f")"
done
add_files luasrc/controller/openclaw.lua
for f in "$REPO_ROOT"/luasrc/openclaw/*.lua; do
	[ -f "$f" ] && add_files "luasrc/openclaw/$(basename "$f")"
done
for f in "$REPO_ROOT"/luasrc/model/cbi/openclaw/*.lua; do
	[ -f "$f" ] && add_files "luasrc/model/cbi/openclaw/$(basename "$f")"
done
for f in "$REPO_ROOT"/luasrc/view/openclaw/*.htm; do
	[ -f "$f" ] && add_files "luasrc/view/openclaw/$(basename "$f")"
done
for f in "$REPO_ROOT"/root/usr/share/rpcd/acl.d/*.json; do
	[ -f "$f" ] && add_files "root/usr/share/rpcd/acl.d/$(basename "$f")"
done
# /usr/share/openclaw 下的脚本与前端 (ui/ 目录整体复制, 单独校验)
for f in "$REPO_ROOT"/root/usr/share/openclaw/*.sh "$REPO_ROOT"/root/usr/share/openclaw/*.js "$REPO_ROOT"/root/usr/share/openclaw/*.json; do
	[ -f "$f" ] && add_files "root/usr/share/openclaw/$(basename "$f")"
done

[ -n "$FILES" ] || fail "no packageable source files detected (parser drift?)"

# ── 逐一校验 SDK 和 IPK，.run 在后面校验完整产物 ──
missing=""
for rel in $FILES; do
	covered "$rel" "$MK"  || missing="${missing}\n  Makefile        缺少 $rel"
	covered "$rel" "$IPK" || missing="${missing}\n  build_ipk.sh    缺少 $rel"
done

if [ -n "$missing" ]; then
	# shellcheck disable=SC2059
	printf "打包清单不一致:$missing\n" >&2
	fail "packaging paths disagree on which files to install"
fi

# ── ui/ 目录与 VERSION ──
for s in "$MK" "$IPK"; do
	grep -Fq 'share/openclaw/ui' "$s" || fail "$(basename "$s") must install the Web PTY ui/ directory"
	grep -Fq 'VERSION' "$s" || fail "$(basename "$s") must ship the VERSION file"
done

# ── 回归钉子 ──
# 这两个文件曾只在 build 脚本里、Makefile 漏装
grep -Fq 'oc-config-interactive.js' "$MK" || fail "Makefile must install oc-config-interactive.js (feeds/SDK builds fell back to the legacy menu without it)"
grep -Fq 'oc-menu-engine.js' "$MK" || fail "Makefile must install oc-menu-engine.js"

# 依赖声明三处必须一致, 且不得丢掉 libstdcpp6 (issue #28: 缺失导致 Node 无法运行)
for s in "$MK" "$IPK" "$RUN"; do
	grep -Fq 'libstdcpp6' "$s" || fail "$(basename "$s") must keep the libstdcpp6 dependency (issue #28)"
done

# feeds 集成: 不得再依赖 luci.mk 的隐式 Package 生成 (issue #60)
# 只看真正的 include 语句, 注释里提到 luci.mk (说明历史原因) 是允许的。
if grep -E '^[[:space:]]*include[[:space:]].*feeds/luci/luci\.mk' "$MK" >/dev/null 2>&1; then
	fail "Makefile must not depend on luci.mk implicit package generation (breaks OpenWrt 25.x feeds, issue #60)"
fi
if grep -E '^[[:space:]]*ifeq[[:space:]]*\(\$\(wildcard[[:space:]].*luci\.mk' "$MK" >/dev/null 2>&1; then
	fail "Makefile must not branch on luci.mk availability (issue #60)"
fi
grep -Fq 'define Package/$(PKG_NAME)' "$MK" || fail "Makefile must define Package/... explicitly"

# 新增的共享数据文件必须显式安装: build 脚本只 cp *.js 通配，
# .json 不会被自动带上 (model-presets.json 曾因此漏装)。
for s in "$MK" "$IPK"; do
	for f in provider-catalog.json openclaw-compat.json; do
		grep -Fq "$f" "$s" \
			|| fail "$(basename "$s") must install $f (the *.js glob does not cover it)"
	done
	grep -Fq 'model-presets.json' "$s" \
		&& fail "$(basename "$s") still references the retired model-presets.json"
done
# Makefile 逐个安装文件 (无通配)，新增的 JS 也必须逐个列出
for f in oc-providers.js oc-config-fixups.js; do
	grep -Fq "$f" "$MK" || fail "Makefile must install $f"
done

# 构建失败、缺文件、错误属主均应使测试失败，不能把打包错误当成跳过。
BUILD_TMP=$(mktemp -d)
trap 'rm -rf "$BUILD_TMP"' EXIT INT TERM
(umask 077; sh "$IPK" "$BUILD_TMP") > "$BUILD_TMP/build.log" 2>&1 || {
	cat "$BUILD_TMP/build.log" >&2
	fail "构建 .ipk 或 .run 失败"
}
python3 - "$BUILD_TMP" "$REPO_ROOT" <<'PYTEST'
import gzip, hashlib, io, pathlib, re, sys, tarfile
out, repo = map(pathlib.Path, sys.argv[1:])
version = (repo / "VERSION").read_text().strip()
def unpack(data):
    files = {}
    with tarfile.open(fileobj=io.BytesIO(data), mode="r:gz") as tf:
        for m in tf:
            assert m.uid == m.gid == 0, (m.name, m.uid, m.gid)
            if m.isdir():
                continue
            path = pathlib.PurePosixPath(m.name)
            assert not path.is_absolute() and ".." not in path.parts and m.isfile(), m.name
            assert str(path) not in files, m.name
            files[str(path)] = (tf.extractfile(m).read(), m.mode & 0o777)
    return files
ipk = unpack((out / f"luci-app-openclaw_{version}-1_all.ipk").read_bytes())
control = unpack(ipk["control.tar.gz"][0])
(out / "postinst").write_bytes(control["postinst"][0])
assert control["conffiles"][0].strip() == b"/etc/config/openclaw"
data = unpack(ipk["data.tar.gz"][0])
header, payload = (out / f"luci-app-openclaw_{version}.run").read_bytes().split(b"\n__ARCHIVE_BELOW__\n", 1)
assert hashlib.sha256(payload).hexdigest().encode() in header
assert (repo / "root/usr/libexec/openclaw-packages.sh").read_bytes() in header
assert b"__FILE_LIST__" not in header and b"__PKG_VERSION__" not in header
(out / "header").write_bytes(header)
assert payload == (out / f"luci-app-openclaw_{version}-1_all.ipk").read_bytes(), ".run 内嵌文件与发布的 .ipk 不一致"
installed = re.search(rb'^Installed-Size: (\d+)$', control['control'][0], re.M)
assert installed and int(installed.group(1)) == len(gzip.decompress(ipk['data.tar.gz'][0])), '包大小须与 OpenWrt 一致'
bins = set(re.findall(r'\$\(INSTALL_BIN\)\s+\S+\s+\$\(1\)/(\S+)', (repo / 'Makefile').read_text()))
assert 'usr/bin/openclaw-env' in bins and bins.issubset(data.keys())
for name, (_, mode) in data.items():
    want = 0o755 if name in bins else 0o600 if name == 'etc/config/openclaw' else 0o644
    assert mode == want, (name, oct(mode), oct(want))
assert data["etc/config/openclaw"][1] == 0o600
assert data["usr/share/openclaw/VERSION"][0].decode().strip() == version
for base, dest in [("root", ""), ("luasrc", "usr/lib/lua/luci/")]:
    for p in (repo / base).rglob("*"):
        if not p.is_file() or p.name.startswith("."):
            continue
        rel = str(p.relative_to(repo / base))
        target = "usr/lib/lua/" + rel if base == "luasrc" and rel.startswith("openclaw/") else dest + rel
        assert target in data and p.read_bytes() == data[target][0], target
PYTEST
sh -n "$BUILD_TMP/header"
sh -n "$BUILD_TMP/postinst"

# 从产物中取出配置处理段，只换掉目的目录，覆盖自定义路径及白名单外的选项。
CONF="$BUILD_TMP/conf"
mkdir "$CONF"
sed -n '/OLD_CONFIG="\/etc\/config\/openclaw"/,/# 执行 uci-defaults/p' "$BUILD_TMP/postinst" | sed "s#/etc/config/#$CONF/#g" > "$BUILD_TMP/merge.sh"
cat > "$CONF/openclaw" <<'EOF'
config openclaw 'main'
	option enabled '1'
	option install_path '/mnt/usb/apps'
	option token 'test-&-value'
	option pty_token 'test-value'
	option console_url 'https://example.test/custom/'
	option channel 'latest'
	option pin_version '2026.10.9'
	option clear_jiti_cache_on_start '1'
	# 额外配置必须保留
	list custom 'one'
EOF
cp "$CONF/openclaw" "$BUILD_TMP/expected"
cp "$REPO_ROOT/root/etc/config/openclaw" "$CONF/openclaw-opkg"
sh "$BUILD_TMP/merge.sh" >/dev/null
cmp "$CONF/openclaw" "$BUILD_TMP/expected" || fail "升级改写了已有配置"
cmp "$CONF"/openclaw.*.bak "$BUILD_TMP/expected" || fail "配置备份不完整"
[ "$(ls -l "$CONF/openclaw" | cut -c1-10)" = "-rw-------" ] || fail "配置权限不正确"
for name in pre-upgrade 20261107112233 custom; do
	touch "$CONF/openclaw.$name.bak"
	chmod 644 "$CONF/openclaw.$name.bak"
done
ln -s openclaw.custom.bak "$CONF/openclaw.20261107112234.bak"
sed -n '/^for bak in /,/^done$/p' "$REPO_ROOT/root/etc/uci-defaults/99-openclaw" | sed "s#/etc/config/#$CONF/#g" > "$BUILD_TMP/modes.sh"
sh "$BUILD_TMP/modes.sh"
for name in pre-upgrade 20261107112233; do
	[ "$(ls -l "$CONF/openclaw.$name.bak" | cut -c1-10)" = "-rw-------" ] || fail "旧版自动备份权限未收紧"
done
[ "$(ls -l "$CONF/openclaw.custom.bak" | cut -c1-10)" = "-rw-r--r--" ] || fail "不得修改其他文件或跟随链接"
echo "ok"
