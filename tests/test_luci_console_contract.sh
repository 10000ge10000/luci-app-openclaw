#!/bin/sh
set -eu

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname "$0")" && pwd)
REPO_ROOT=$(CDPATH= cd -- "$SCRIPT_DIR/.." && pwd)
CONSOLE_VIEW="$REPO_ROOT/luasrc/view/openclaw/console.htm"

fail() {
	echo "FAIL: $1" >&2
	exit 1
}

grep -Fq "console_utils.normalize_https_url" "$CONSOLE_VIEW" || fail "console view should validate console_url with the shared helper"
grep -Fq "uciHttpsConsoleUrl" "$CONSOLE_VIEW" || fail "console view should expose uciHttpsConsoleUrl to JavaScript"
grep -Fq "'http://' + host + ':' + gwPort" "$CONSOLE_VIEW" || fail "console view should fall back to HTTP host:port"
grep -Fq "SSH localhost 隧道" "$CONSOLE_VIEW" || fail "console view should explain the localhost tunnel"
grep -Fq "127.0.0.1:18790:127.0.0.1:" "$CONSOLE_VIEW" || fail "console view should generate the localhost tunnel command"
grep -Fq "访问条件提示" "$CONSOLE_VIEW" || fail "console view should provide access conditions hint for secure context"
grep -Fq "getExternalConsoleUrl" "$CONSOLE_VIEW" || fail "console view should separate embedded and external URLs"
grep -Fq "data-console-url" "$CONSOLE_VIEW" || fail "console URL should be passed through an escaped HTML attribute"
if grep -Fq "var uciHttpsConsoleUrl = '<%=" "$CONSOLE_VIEW"; then
	fail "console URL must not be interpolated into a JavaScript string"
fi
# #108: OpenClaw Control UI 固定返回 X-Frame-Options: DENY 与 frame-ancestors 'none'，
# iframe 内嵌必然被浏览器拒绝 ("拒绝连接")。控制台只能以顶级窗口打开。
if grep -Fq "createElement('iframe')" "$CONSOLE_VIEW" || grep -Fq "<iframe" "$CONSOLE_VIEW"; then
	fail "console view must not embed the OpenClaw Control UI in an iframe (upstream sends X-Frame-Options: DENY)"
fi
grep -Fq "showLauncher(externalUrl)" "$CONSOLE_VIEW" || fail "console view should show a top-level launcher once the gateway is running"
grep -Fq 'id="oc-console-launch-btn"' "$CONSOLE_VIEW" || fail "console view should provide a launch button"
launcher=$(sed -n '/function showLauncher/,/^\t}/p' "$CONSOLE_VIEW")
printf '%s' "$launcher" | grep -Fq 'target="_blank"' || fail "launcher must open the console in a new top-level window"
printf '%s' "$launcher" | grep -Fq 'rel="noopener noreferrer"' || fail "launcher must not leak window.opener / referrer"

if grep -Fq 'window.location.protocol' "$CONSOLE_VIEW"; then
	fail "console view should not reuse the LuCI page protocol for the gateway URL"
fi

custom_url_branch=$(sed -n '/function getExternalConsoleUrl/,/^\t}/p' "$CONSOLE_VIEW")
printf '%s' "$custom_url_branch" | grep -Fq "return uciHttpsConsoleUrl" || fail "custom HTTPS URL should be external-only"
if printf '%s' "$custom_url_branch" | grep -Fq "appendGatewayToken(uciHttpsConsoleUrl)"; then
	fail "custom HTTPS URL must never receive the Gateway token"
fi

# #108: bind=loopback 且没有 HTTPS 控制台地址时，提示弹出需要走 SSH 隧道，而不是引导用户改绑定。
grep -Fq 'data-gateway-bind="<%=console_utils.html_attr(gateway_bind)%>"' "$CONSOLE_VIEW" || fail "gateway bind should be passed through an escaped HTML attribute"
grep -Fq 'id="oc-console-loopback-hint"' "$CONSOLE_VIEW" || fail "console view should warn when the gateway only listens on loopback"
loopback_branch=$(sed -n '/function updateLoopbackHint/,/^\t}/p' "$CONSOLE_VIEW")
printf '%s' "$loopback_branch" | grep -Fq "gatewayBind !== 'loopback'" || fail "loopback hint should depend on the UCI bind mode"
printf '%s' "$loopback_branch" | grep -Fq "hasHttpsConsole" || fail "loopback hint should be skipped when an HTTPS console URL is configured"
printf '%s' "$loopback_branch" | grep -Fq "tunnelCommand" || fail "loopback hint should show the SSH tunnel command"
grep -Fq "updateLoopbackHint(isLocalHost)" "$CONSOLE_VIEW" || fail "context hint update should refresh the loopback hint"

cr=$(printf '\r')
if LC_ALL=C grep -q "$cr" "$CONSOLE_VIEW"; then
	fail "console view should use LF line endings"
fi

echo "ok"
