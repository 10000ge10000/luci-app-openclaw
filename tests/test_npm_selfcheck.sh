#!/bin/sh
# npm 运行时自检契约 (#109)。
#
# 背景: 用户升级时 npm pack 报 "Class extends value undefined is not a constructor or null"。
# 这是 npm 自身无法运行 (运行时文件损坏或不完整) 的表现，而旧实现:
#   - 升级流程直到 npm pack 才失败，只打印 npm 原始错误，没有修复指引
#   - setup 只比较 Node 版本号，版本满足即跳过下载，「安装运行环境」修不好损坏的 npm
#   - 已安装时 setup 直接退出，用户只能卸载重装
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
REPO_ROOT=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
ENV_SCRIPT="$REPO_ROOT/root/usr/bin/openclaw-env"

fail() {
	echo "FAIL: $1" >&2
	exit 1
}

# ── 静态契约 ──
upgrade_body=$(awk '/^upgrade_openclaw\(\) \{/,/^}/' "$ENV_SCRIPT")
selfcheck_line=$(printf '%s\n' "$upgrade_body" | grep -n 'if ! npm_selfcheck; then' | head -1 | cut -d: -f1)
pack_line=$(printf '%s\n' "$upgrade_body" | grep -n '"$NPM_BIN" pack' | head -1 | cut -d: -f1)
[ -n "$selfcheck_line" ] || fail "upgrade must run npm_selfcheck"
[ -n "$pack_line" ] || fail "upgrade must run npm pack"
[ "$selfcheck_line" -lt "$pack_line" ] || fail "npm_selfcheck must run before npm pack in upgrade"

download_body=$(awk '/^download_node\(\) \{/,/^}/' "$ENV_SCRIPT")
printf '%s\n' "$download_body" | grep -Fq 'if npm_selfcheck; then' \
	|| fail "download_node must not skip a same-version runtime whose npm is broken"

setup_body=$(awk '/^do_setup\(\) \{/,/^}/' "$ENV_SCRIPT")
printf '%s\n' "$setup_body" | grep -Fq 'if [ -e "$NPM_BIN" ] && ! npm_selfcheck; then' \
	|| fail "setup must repair the Node.js runtime only when npm exists but is broken (#109, #113)"
repair_branch=$(printf '%s\n' "$setup_body" | awk '/! npm_selfcheck; then/,/^\t\tfi$/')
if printf '%s\n' "$repair_branch" | grep -Fq 'OC_SETUP_CLEANUP=1'; then
	fail "runtime repair must never enable partial-install cleanup (it would delete an existing install)"
fi

# 预放置安装 (#113): 已有程序文件但未初始化时补齐初始化，且不得下载或解压
preplaced_branch=$(printf '%s\n' "$setup_body" | awk '/if \[ ! -f "\$OC_DATA\/.openclaw\/openclaw.json" \]; then/,/^\t\tfi$/')
[ -n "$preplaced_branch" ] || fail "setup must initialize a pre-placed install that has no openclaw.json (#113)"
for want in ensure_openclaw_user assert_node_runtime init_openclaw; do
	printf '%s\n' "$preplaced_branch" | grep -Fq "$want" || fail "pre-placed init branch must call $want"
done
if printf '%s\n' "$preplaced_branch" | grep -Eq 'download_node|install_openclaw[^_]|tar x'; then
	fail "pre-placed init branch must not download or extract anything (#113 devices reset on bulk writes)"
fi

# ── 行为契约: 抽出 npm_selfcheck 单独执行 ──
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT INT TERM

awk '/^NPM_SELFCHECK_OUTPUT=""$/ { grab = 1 } grab { print } grab && /^}$/ { exit }' "$ENV_SCRIPT" > "$WORK/selfcheck.sh"
grep -q '^npm_selfcheck() {' "$WORK/selfcheck.sh" || fail "cannot extract npm_selfcheck"

check() {
	NPM_BIN="$1" sh -c ". \"$WORK/selfcheck.sh\"; if npm_selfcheck; then echo PASS; else echo \"FAILED:\$NPM_SELFCHECK_OUTPUT\"; fi"
}

cat > "$WORK/npm-ok" <<'EOF'
#!/bin/sh
echo "10.9.1"
EOF
cat > "$WORK/npm-broken" <<'EOF'
#!/bin/sh
echo "npm error Class extends value undefined is not a constructor or null" >&2
exit 1
EOF
cat > "$WORK/npm-garbage" <<'EOF'
#!/bin/sh
echo "Segmentation fault"
EOF
chmod 755 "$WORK/npm-ok" "$WORK/npm-broken" "$WORK/npm-garbage"

[ "$(check "$WORK/npm-ok")" = "PASS" ] || fail "working npm must pass self-check"
out=$(check "$WORK/npm-broken")
case "$out" in
	FAILED:*"Class extends value undefined"*) ;;
	*) fail "broken npm must fail self-check and keep its error output (got: $out)" ;;
esac
case "$(check "$WORK/npm-garbage")" in
	FAILED:*) ;;
	*) fail "npm --version without a version number must fail self-check" ;;
esac
case "$(check "$WORK/does-not-exist")" in
	FAILED:*) ;;
	*) fail "missing npm must fail self-check" ;;
esac

# npm 缓存不得落在根分区的 $HOME/.npm；命令无论成败、函数内部即使直接 exit，结束后都要删掉缓存
grep -q 'export npm_config_cache="${npm_config_cache:-$OC_NPM_CACHE}"' "$ENV_SCRIPT" \
	|| fail "openclaw-env must move the npm cache off the root overlay"
grep -q 'OC_NPM_CACHE="${OC_INSTALL_PATH}/.npm-cache"' "$ENV_SCRIPT" \
	|| fail "npm cache must live on the install path's partition"
sed -n '/^oc_run_with_npm_cache_cleanup()/,/^}/p' "$ENV_SCRIPT" > "$WORK/cache.sh"
grep -q '^oc_run_with_npm_cache_cleanup()' "$WORK/cache.sh" || fail "openclaw-env must define oc_run_with_npm_cache_cleanup"
for case_rc in 0 3; do
	mkdir -p "$WORK/npmcache/_cacache"
	rc=0
	OC_NPM_CACHE="$WORK/npmcache" sh -c '. "$1"; work() { [ "$2" = 0 ] && return 0; exit "$2"; }; oc_run_with_npm_cache_cleanup work x "$2"' \
		sh "$WORK/cache.sh" "$case_rc" || rc=$?
	[ "$rc" = "$case_rc" ] || fail "wrapper must keep the exit code (want $case_rc, got $rc)"
	[ ! -e "$WORK/npmcache" ] || fail "npm cache must be removed after the command (rc=$case_rc)"
done
# openclaw-env 依赖 set -e: 包装后中途失败的步骤仍要中止，不能继续往下执行
out=$(OC_NPM_CACHE="$WORK/npmcache" sh -c 'set -e; . "$1"; work() { false; echo CONTINUED; }; oc_run_with_npm_cache_cleanup work' \
	sh "$WORK/cache.sh" 2>&1) && fail "a failing step must make the wrapper fail"
case "$out" in *CONTINUED*) fail "set -e must stay in effect inside the wrapper" ;; esac

# 「检测升级」查询 dist-tags 时 npm 会把 openclaw 包元数据 (约 28MB) 写进缓存：
# 必须用一次性缓存目录并删掉，同时不能动安装/升级正在用的 $OC_NPM_CACHE
sed -n '/^fetch_upstream_disttags()/,/^}/p' "$ENV_SCRIPT" > "$WORK/tags.sh"
grep -q '^fetch_upstream_disttags()' "$WORK/tags.sh" || fail "openclaw-env must define fetch_upstream_disttags"
cat > "$WORK/fake-npm" <<'NPM'
#!/bin/sh
[ -n "$npm_config_cache" ] || exit 9
mkdir -p "$npm_config_cache/_cacache" && echo blob > "$npm_config_cache/_cacache/packument"
echo "$npm_config_cache" > "$FAKE_NPM_SEEN"
[ "${FAKE_NPM_FAIL:-0}" = 1 ] && exit 1
echo '{"latest":"2026.10.1"}'
NPM
chmod +x "$WORK/fake-npm"
for fake_fail in 0 1; do
	mkdir -p "$WORK/shared/_cacache"; echo keep > "$WORK/shared/_cacache/in-use"
	rc=0
	out=$(OC_NPM_CACHE="$WORK/shared" npm_config_cache="$WORK/shared" NPM_BIN="$WORK/fake-npm" FAKE_NPM_SEEN="$WORK/seen" FAKE_NPM_FAIL=$fake_fail \
		sh -c 'set -e; . "$1"; fetch_upstream_disttags; printf "%s" "$OC_UPSTREAM_TAGS_JSON"' sh "$WORK/tags.sh") || rc=$?
	seen=$(cat "$WORK/seen")
	[ "$seen" != "$WORK/shared" ] || fail "dist-tags query must not use the shared install cache"
	[ ! -e "$seen" ] || fail "dist-tags query must remove its temporary cache (fail=$fake_fail)"
	[ -f "$WORK/shared/_cacache/in-use" ] || fail "dist-tags query must not delete the shared install cache"
	if [ "$fake_fail" = 0 ]; then
		[ "$rc" = 0 ] && [ "$out" = '{"latest":"2026.10.1"}' ] || fail "dist-tags query should return the tags (rc=$rc out=$out)"
	else
		[ "$rc" != 0 ] || fail "failed npm view must make fetch_upstream_disttags fail"
	fi
	rm -rf "$WORK/shared" "$WORK/seen"
done

# 升级插件时清理 2.3.1 遗留的缓存，但安装/升级任务在跑时不能删
UCI_DEFAULTS="$(dirname "$ENV_SCRIPT")/../../etc/uci-defaults/99-openclaw"
grep -q 'rm -rf "$OC_INSTALL_PATH/.npm-cache"' "$UCI_DEFAULTS" || fail "uci-defaults must clean the leftover npm cache"
grep -q 'kill -0 "$_oc_setup_pid"' "$UCI_DEFAULTS" || fail "leftover cache cleanup must skip a running setup/upgrade"

echo "ok"
