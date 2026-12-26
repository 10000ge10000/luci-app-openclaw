#!/bin/sh
# 用假发布记录和无副作用的安装器验证下载、摘要与退出码传播。
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT INT TERM
fail() { echo "FAIL: $*" >&2; exit 1; }
mkdir "$WORK/bin"
export WORK PATH="$WORK/bin:$PATH"
sed "s|/usr/share/openclaw/VERSION|$WORK/VERSION|g;s|/tmp/openclaw-update|$WORK/openclaw-update|g" \
	"$ROOT/root/usr/libexec/openclaw-plugin-update.sh" > "$WORK/update.sh"
cat > "$WORK/asset" <<'EOF'
#!/bin/sh
echo installed >> "$WORK/called"
[ "$TEST_CASE" != install-failed ] || exit 6
[ "$TEST_CASE" = stale ] || echo 2.3.9 > "$WORK/VERSION"
exit 0
EOF
cat > "$WORK/bin/curl" <<'EOF'
#!/bin/sh
while [ $# -gt 0 ]; do
	case "$1" in
	-o) out="$2"; shift ;;
	https://*) url="$1" ;;
	esac
	shift
done
case "$url" in
	*/releases/tags/v2.3.9)
		[ "$TEST_CASE" != api-error ] || exit 22
		echo '{}' > "$out" ;;
	*/download/v2.3.9/luci-app-openclaw_2.3.9.run)
		[ "$TEST_CASE" != download-error ] || exit 22
		cp "$WORK/asset" "$out"
		if [ "$TEST_CASE" = modified ]; then printf '%020000d\n' 0 >> "$out"; fi ;;
	*) exit 99 ;;
esac
EOF
cat > "$WORK/bin/jsonfilter" <<'EOF'
#!/bin/sh
case "$4" in
	@.tag_name) if [ "$TEST_CASE" = wrong-tag ]; then echo v2.4.0; else echo v2.3.9; fi ;;
	'@.assets[@.name="luci-app-openclaw_2.3.9.run"].digest')
		[ "$TEST_CASE" != missing-digest ] || exit 1
		printf 'sha256:%s\n' "$HASH" ;;
	*) exit 99 ;;
esac
EOF
chmod +x "$WORK/bin/"*
HASH=$(node -e 'console.log(require("crypto").createHash("sha256").update(require("fs").readFileSync(process.argv[1])).digest("hex"))' "$WORK/asset")
export HASH TEST_CASE
run() {
	rc=0
	sh "$WORK/update.sh" "$1" >"$WORK/log" 2>&1 || rc=$?
	[ "$rc" = "$2" ] || { cat "$WORK/log" >&2; fail "退出码不符：$TEST_CASE ($rc)"; }
	[ -z "$(find "$WORK" -type d -name 'openclaw-update.*')" ] || fail "未清理临时包"
}
TEST_CASE=invalid
run '..' 2
run '2.3' 2
for TEST_CASE in api-error wrong-tag missing-digest download-error modified; do
	run 2.3.9 1
	[ ! -e "$WORK/called" ] || fail "$TEST_CASE 不应运行安装器"
done
TEST_CASE=install-failed; run 2.3.9 6
TEST_CASE=stale; run 2.3.9 1
TEST_CASE=ok; run 2.3.9 0
[ "$(wc -l < "$WORK/called" | tr -d ' ')" = 3 ] || fail "安装器调用次数不符"
echo "ok"
