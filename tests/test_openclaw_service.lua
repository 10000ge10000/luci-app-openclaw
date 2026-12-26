package.path = "./luasrc/?.lua;" .. package.path
local service = require "openclaw.service"
local function role(pid)
	if pid == "42" then return "gateway" end
	if pid == "53" then return "pty" end
	return "other"
end
local function parse(output) return service.parse(output, "18789", "18793", role) end

local s = parse([[
tcp 0 0 127.0.0.1:18789 0.0.0.0:* LISTEN 42/openclaw-gate
tcp 0 0 ::1:18789 :::* LISTEN 42/openclaw-gate
tcp 0 0 0.0.0.0:18793 0.0.0.0:* LISTEN 53/node
]])
assert(s.gateway.state == "running" and s.gateway.pid == "42" and s.gateway.scope == "loopback")
assert(s.pty.state == "running" and s.pty.pid == "53")
s = parse([[
LISTEN 0 511 [::1]:18789 [::]:* users:(("openclaw-gate",pid=42,fd=4))
LISTEN 0 511 0.0.0.0:18789 0.0.0.0:* users:(("openclaw-gate",pid=42,fd=8))
tcp LISTEN 0 511 *:18793 *:* users:(("node",pid=53,fd=8))
]])
assert(s.gateway.state == "running" and s.gateway.scope == "lan" and s.gateway.pid == "42")
assert(s.pty.state == "running" and s.pty.pid == "53")
s = parse([[
udp 0 0 0.0.0.0:18789 0.0.0.0:* 8/dns
tcp 0 0 127.0.0.1:41889 127.0.0.1:18789 ESTABLISHED 42/node
tcp 0 0 127.0.0.1:18793 0.0.0.0:* LISTEN -
]])
assert(s.gateway.state == "none" and s.pty.state == "unknown")
s = parse([[
tcp 0 0 ::1:18789 :::* LISTEN 42/openclaw-gate
tcp 0 0 0.0.0.0:18789 0.0.0.0:* LISTEN 98/other
tcp 0 0 0.0.0.0:18793 0.0.0.0:* LISTEN 42/node
]])
assert(s.gateway.state == "conflict" and s.gateway.pid == "98" and s.pty.state == "conflict")
assert(service.argv_role("openclaw-gateway\0\0") == "gateway")
assert(service.argv_role("/opt/node\0/opt/openclaw.mjs\0gateway\0run\0") == "gateway")
assert(service.argv_role("node\0/usr/share/openclaw/web-pty.js\0") == "pty")
assert(service.argv_role("node\0/other/web-pty.js\0") == "other")
assert(service.argv_role("sh\0-c\0openclaw-gateway\0") == "other")
assert(service.argv_role("node\0task.js\0gateway\0run\0") == "other")
print("ok")
