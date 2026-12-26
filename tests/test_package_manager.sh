#!/bin/sh
# #108：在没有 opkg 的固件上、软件源故障时和二次升级时，检查真正的补包行为。
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT INT TERM
fail() { echo "FAIL: $*" >&2; exit 1; }
mkdir "$WORK/bin"
ln -s "$(command -v awk)" "$WORK/bin/awk"
cat > "$WORK/pm" <<'EOF'
#!/bin/sh
echo "$*" >> "$WORK/calls"
case "$1" in
	list-installed)
		[ -z "$QUERY_FAIL" ] || exit 1
		while read -r name; do printf '%s\t- 1.0\n' "$name"; done < "$WORK/installed" ;;
	info)
		[ "$2" = -e ] || exit 2
		while read -r name; do [ "$name" != "$3" ] || exit 0; done < "$WORK/installed"
		exit 1 ;;
	update) exit 0 ;;
	install|add)
		[ -z "$ADD_FAIL" ] || exit 3
		[ -z "$FALSE_OK" ] || exit 0
		shift
		printf '%s\n' "$@" >> "$WORK/installed" ;;
	*) exit 10 ;;
esac
EOF
chmod +x "$WORK/pm"
export WORK
run() {
	PATH="$WORK/bin" /bin/sh -c '. "$1"; shift; oc_install_packages "$@"' sh "$ROOT/root/usr/libexec/openclaw-packages.sh" luci-compat luci-base curl openssl-util script-utils tar libstdcpp6
}
: > "$WORK/calls"
if run >/dev/null 2>&1; then fail "没有包管理器也报成功"; fi
for pm in opkg apk; do
	ln -s "$WORK/pm" "$WORK/bin/$pm"
	install=install
	[ "$pm" != apk ] || install=add
	printf '%s\n' luci-base curl openssl-util tar-extra script-utils libstdcpp6 > "$WORK/installed"
	: > "$WORK/calls"
	if [ "$pm" = opkg ]; then
		if ( export QUERY_FAIL=1; run ) >/dev/null 2>&1; then fail "查询异常仍成功"; fi
		! grep -q '^update' "$WORK/calls" || fail "查询异常不应触发补装"
	fi
	if ( export ADD_FAIL=1; run ) >/dev/null 2>&1; then fail "$pm 安装失败仍成功"; fi
	if ( export FALSE_OK=1; run ) >/dev/null 2>&1; then fail "$pm 未复查依赖"; fi
	: > "$WORK/calls"
	run >/dev/null
	[ "$(grep -c '^update$' "$WORK/calls")" = 1 ] || fail "$pm 刷新次数错误"
	grep -qx "$install luci-compat tar" "$WORK/calls" || fail "$pm 没有按缺失项一次补装"
	: > "$WORK/calls"
	run >/dev/null
	! grep -Eq '^(update|install|add)' "$WORK/calls" || fail "$pm 重装时仍访问软件源"
	rm "$WORK/bin/$pm"
done
echo "ok"
