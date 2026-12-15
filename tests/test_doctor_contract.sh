#!/bin/sh
# 诊断按钮 (#114) 契约：只读诊断走 doctor --lint；修复复用 init.d 的 doctor --fix 流程。
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
REPO_ROOT=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
CONTROLLER="$REPO_ROOT/luasrc/controller/openclaw.lua"
BASIC="$REPO_ROOT/luasrc/model/cbi/openclaw/basic.lua"
INITD="$REPO_ROOT/root/etc/init.d/openclaw"

fail() {
	echo "FAIL: $1" >&2
	exit 1
}

grep -Fq '"openclaw", "doctor"}, post("action_doctor")' "$CONTROLLER" || fail "doctor endpoint must be a post() endpoint"
grep -Fq '"openclaw", "doctor_result"}, call("action_doctor_result")' "$CONTROLLER" || fail "doctor_result endpoint must be registered"

doctor_api=$(sed -n '/^-- 诊断 API (#114)/,$p' "$CONTROLLER")
[ -n "$doctor_api" ] || fail "doctor API section missing"
printf '%s' "$doctor_api" | grep -Fq 'openclaw_cli_user_cmd("doctor --lint", DOCTOR_TIMEOUT)' || fail "lint must run as the openclaw user with a timeout"
printf '%s' "$doctor_api" | grep -Fq 'umask 077' || fail "doctor output file must not be world-readable"
# 修复不能在控制器里直接跑 doctor --fix：init.d 之后还要做 config validate、权限修复与 token 同步
if printf '%s' "$doctor_api" | grep -Fq 'doctor --fix"' || printf '%s' "$doctor_api" | grep -Fq "doctor --fix'"; then
	fail "controller must not execute doctor --fix directly"
fi
printf '%s' "$doctor_api" | grep -Fq '/data/.openclaw/.doctor_ran_version' || fail "fix must clear the init.d doctor version marker"
printf '%s' "$doctor_api" | grep -Fq '/etc/init.d/openclaw restart' || fail "fix must restart through init.d"
grep -Fq 'local version_marker="${OC_DATA}/.openclaw/.doctor_ran_version"' "$INITD" || fail "init.d marker path changed; update the doctor fix endpoint"
printf '%s' "$doctor_api" | grep -Fq 'DOCTOR_BUSY' || fail "fix must refuse while setup/upgrade is running"
printf '%s' "$doctor_api" | grep -Fq 'pid_file_alive("/tmp/openclaw-setup.pid")' || fail "fix must check the setup/upgrade job"

grep -Fq 'onclick="ocDoctorRun()" id="btn-doctor"' "$BASIC" || fail "basic page must provide the doctor button"
fix_fn=$(grep -F "'function ocDoctorFix(){'" -A3 "$BASIC")
printf '%s' "$fix_fn" | grep -Fq 'if(!confirm(' || fail "fix must ask for confirmation before restarting"
render_fn=$(sed -n "/'function ocDoctorRender(r){'/,/^	html\[#html+1\] = '}'$/p" "$BASIC")
for field in f.message f.fix_hint f.check_id; do
	printf '%s' "$render_fn" | grep -Fq "ocEscapeHtml($field)" || fail "$field must be HTML-escaped"
done
post_lines=$(grep -F "doctor_url .. '\"," "$BASIC" | grep -F 'XHR()).post(' || true)
[ "$(printf '%s\n' "$post_lines" | grep -c 'post(')" = 2 ] || fail "expected the lint and fix POST calls"
[ "$(printf '%s\n' "$post_lines" | grep -c 'token:ocCsrfToken')" = 2 ] || fail "doctor POST must carry the CSRF token"

# 复查意见：PID 会被回收，结束判断以 exit 文件为准；禁用服务时拒绝修复；修复期间加锁；stderr 单独存放
printf '%s' "$doctor_api" | grep -Fq 'if nixio.fs.stat(DOCTOR_EXIT, "type") then return false end' || fail "lint completion must be decided by the exit file"
printf '%s' "$doctor_api" | grep -Fq 'DOCTOR_SERVICE_DISABLED' || fail "fix must refuse when the service is disabled"
printf '%s' "$doctor_api" | grep -Fq 'DOCTOR_FIX_RUNNING' || fail "fix must refuse while a previous fix is running"
printf '%s' "$doctor_api" | grep -Fq '" 2> " .. DOCTOR_ERR' || fail "lint stderr must be kept apart from the JSON on stdout"
printf '%s' "$doctor_api" | grep -Fq 'openclaw_env_job_running()' || fail "fix must detect setup/upgrade started from SSH as well"

echo "ok"
