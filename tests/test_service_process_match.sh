#!/bin/sh
# 服务进程识别与启动前权限检查。
#
# 1. pgrep -f 是子串匹配: 旧代码的 "openclaw.*gateway.*run" 会杀掉命令行里恰好含这些词的
#    无关进程 (管理员的 logread | grep、LuCI 轮询状态的 sh -c ... gateway.running)。
#    现在按 argv 判断，行为测试需要 /proc 和 node，只在 Linux 上执行。
# 2. #114: 安装路径某级目录不允许其他用户进入时，procd 以 openclaw 用户 exec Node 失败，
#    只留下退出码 127。启动前要补 o+x 并实测，失败时写日志。
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
REPO_ROOT=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
INITD="$REPO_ROOT/root/etc/init.d/openclaw"
CONTROLLER="$REPO_ROOT/luasrc/controller/openclaw.lua"
UPGRADE_STATE="$REPO_ROOT/root/usr/libexec/openclaw-upgrade-state.sh"

fail() {
	echo "FAIL: $1" >&2
	exit 1
}

# ── 静态 ──
if grep -n 'pgrep -f "openclaw\.\*gateway\.\*run"' "$INITD" "$UPGRADE_STATE" "$CONTROLLER"; then
	fail "broad pgrep pattern can kill unrelated shells"
fi
if grep -nE 'pgrep -f .?openclaw-gateway[^"]*\| *xargs' "$CONTROLLER"; then
	fail "controller must not pipe pgrep -f openclaw-gateway into kill (matches its own sh -c)"
fi
if grep -rn 'stat -c' "$REPO_ROOT/root" "$REPO_ROOT/luasrc"; then
	fail "runtime code must not call stat -c (BusyBox usually ships without stat)"
fi
awk '/^start_service\(\)/,/procd_open_instance "gateway"/' "$INITD" | grep -q '_oc_ensure_user_exec' \
	|| fail "start_service must check that the openclaw user can exec Node before launching the gateway"
grep -q "String(d.gateway_exit_code) === '127'" "$REPO_ROOT/luasrc/view/openclaw/status.htm" \
	|| fail "status panel must explain exit code 127"

WORK=$(mktemp -d)
DECOY="" CHILD="" MAIN=""
cleanup() {
	for p in $DECOY $CHILD $MAIN; do
		[ -z "$p" ] || kill -9 "$p" 2>/dev/null || true
	done
	rm -rf "$WORK"
}
trap cleanup EXIT INT TERM

sed -n '/^_oc_user_node()/,/^}/p; /^_oc_path_ancestors()/,/^}/p; /^_oc_ensure_user_exec()/,/^}/p' "$INITD" > "$WORK/funcs.sh"
for fn in _oc_user_node _oc_path_ancestors _oc_ensure_user_exec; do
	grep -q "^${fn}()" "$WORK/funcs.sh" || fail "init.d must define ${fn}"
done

# ── 行为: 启动前权限修复 (替身命令，任何平台都能跑) ──
# 安装在 $LOCKED/oc 下: LOCKED 属 root 且没有 o+x，需要修；oc/node 属 openclaw 也没有 o+x，
# 但服务用户是属主，不能动；其它目录按正常权限。
LOCKED="$WORK/locked"
mkdir -p "$LOCKED/oc/node/bin" "$LOCKED/oc/global" "$LOCKED/oc/data" "$WORK/bin"
cat > "$WORK/bin/ls" <<EOF
#!/bin/sh
d="\$2"
case "\$d" in
	"$LOCKED") echo "drwx--x--- 3 root root 4096 Dec 11 11:00 \$d" ;;
	"$LOCKED"/oc/node) echo "drwxr-x--- 3 openclaw openclaw 4096 Dec 11 11:00 \$d" ;;
	"$LOCKED"/*) echo "drwxr-xr-x 3 openclaw openclaw 4096 Dec 11 11:00 \$d" ;;
	*) echo "drwxr-xr-x 3 root root 4096 Dec 11 11:00 \$d" ;;
esac
EOF
cat > "$WORK/bin/chmod" <<EOF
#!/bin/sh
echo "\$*" >> "$WORK/chmod.log"
EOF
cat > "$WORK/bin/logger" <<EOF
#!/bin/sh
echo "\$*" >> "$WORK/logger.log"
EOF
cat > "$WORK/bin/id" <<'EOF'
#!/bin/sh
echo 1000
EOF
cat > "$WORK/bin/start-stop-daemon" <<EOF
#!/bin/sh
echo "\$*" >> "$WORK/ssd.log"
if [ -f "$WORK/ssd.fail" ] || [ ! -f "$WORK/chmod.log" ]; then
	echo "start-stop-daemon: cannot run 'node': Permission denied"
	exit 1
fi
echo v24.22.2
EOF
chmod +x "$WORK/bin/"*

run_exec_check() {
	PATH="$WORK/bin:$PATH" NODE_BASE="$LOCKED/oc/node" OC_GLOBAL="$LOCKED/oc/global" OC_DATA="$LOCKED/oc/data" \
		NODE_BIN="$LOCKED/oc/node/bin/node" sh -c '. "$1"; _oc_ensure_user_exec "$2"' sh "$WORK/funcs.sh" "${1:-}"
}

if run_exec_check check >/dev/null; then fail "只读检查必须返回真实的失败状态"; fi
[ ! -e "$WORK/chmod.log" ] || fail "只读检查不可修改权限"
out=$(run_exec_check)
[ "$(cat "$WORK/chmod.log" 2>/dev/null)" = "o+x $LOCKED" ] \
	|| fail "only the ancestor lacking o+x must be fixed (chmod log: $(cat "$WORK/chmod.log" 2>/dev/null))"
grep -q -- "-c openclaw:openclaw -x $LOCKED/oc/node/bin/node -- --version" "$WORK/ssd.log" \
	|| fail "must probe Node as the openclaw user"
grep -q "$LOCKED" "$WORK/logger.log" || fail "permission repair must be logged"
[ -z "$out" ] || fail "successful probe must stay quiet (got: $out)"

run_exec_check >/dev/null
[ "$(wc -l < "$WORK/chmod.log" | tr -d ' ')" = 1 ] || fail "探测成功时不应更改权限"
: > "$WORK/logger.log"
touch "$WORK/ssd.fail"
if out=$(run_exec_check); then fail "重试失败后仍允许 procd 启动"; fi
grep -q "无法执行 $LOCKED/oc/node/bin/node (退出码 1)" "$WORK/logger.log" || fail "failed probe must log the reason"
grep -q 'Permission denied' "$WORK/logger.log" || fail "failed probe must keep the original error text"
case "$out" in *"无法执行"*) ;; *) fail "failed probe must tell the caller (got: $out)" ;; esac

# 在没有 su 的固件上，start-stop-daemon 失败后 rm -f 成功不能吞掉退出码。
sed -n '/^run_openclaw_cli_as_user()/,/^)/p; /^[[:space:]]*_run_doctor_fix()/,/^[[:space:]]*}/p' "$INITD" >> "$WORK/funcs.sh"
touch "$LOCKED/oc/node/bin/node"
chmod +x "$LOCKED/oc/node/bin/node"
if PATH="$WORK/bin:$PATH" NODE_BIN="$LOCKED/oc/node/bin/node" OC_DATA="$LOCKED/oc/data" \
	sh -c '. "$1"; _run_doctor_fix /test/openclaw.mjs' sh "$WORK/funcs.sh"; then
	fail "doctor --fix 失败不可记录为修复成功"
fi
grep -Fq '/test/openclaw.mjs doctor --fix' "$WORK/ssd.log" || fail "doctor 必须以服务用户执行"
# 向已识别的网关发信号之前必须判断进程归属。
if grep -Eq 'kill .*"(\$port_pid|\$_spid|\$gw_pid2)"' "$INITD" "$REPO_ROOT/root/usr/share/openclaw/oc-config.sh"; then
	fail "仅凭端口获取的 PID 不能用于停止服务"
fi

# ── 行为: argv 识别 (需要 /proc 与 node) ──
NODE="${OC_TEST_NODE:-$(command -v node 2>/dev/null || true)}"
if [ ! -r /proc/self/cmdline ] || [ -z "$NODE" ]; then
	echo "ok (argv matching skipped: needs Linux /proc and node)"
	exit 0
fi

# 诱饵 shell 的命令行同时含 "openclaw ... gateway ... run" 和 "openclaw-gateway"，不得被识别
( sh -c 'sleep 60; : openclaw instances.gateway.running openclaw-gateway' >/dev/null 2>&1 & echo $! > "$WORK/decoy.pid" )
# 与真实网关子进程一样把进程标题改成 openclaw-gateway
( "$NODE" -e 'process.title="openclaw-gateway"; setTimeout(()=>{}, 60000)' >/dev/null 2>&1 & echo $! > "$WORK/child.pid" )
# 与真实网关主进程一样是 node <入口> gateway run
echo 'setTimeout(()=>{}, 60000)' > "$WORK/openclaw.mjs"
( "$NODE" "$WORK/openclaw.mjs" gateway run --port 1 >/dev/null 2>&1 & echo $! > "$WORK/main.pid" )
DECOY=$(cat "$WORK/decoy.pid")
CHILD=$(cat "$WORK/child.pid")
MAIN=$(cat "$WORK/main.pid")
sleep 1

LUA=$(command -v lua5.1 || command -v lua || true)
if [ -n "$LUA" ]; then
	"$LUA" - "$REPO_ROOT" "$DECOY" "$CHILD" "$MAIN" <<'LUA'
package.path = arg[1] .. "/luasrc/?.lua;" .. package.path
local service = require "openclaw.service"
for i = 2, 4 do
	local f = assert(io.open("/proc/" .. arg[i] .. "/cmdline", "rb"))
	local role = service.argv_role(f:read("*a"))
	f:close()
	assert(role == (i == 2 and "other" or "gateway"), "错误识别进程 " .. arg[i])
end
LUA
fi
echo "ok"
