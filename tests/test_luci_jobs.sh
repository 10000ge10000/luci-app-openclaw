#!/bin/sh
# 在独立目录实际运行后台任务，覆盖并发、崩溃和 PID 复用。
set -eu
ROOT=$(CDPATH= cd -- "$(dirname "$0")/.." && pwd)
LUA=$(command -v lua5.1 || command -v lua || true)
[ -n "$LUA" ] || { echo 'SKIP: Lua unavailable'; exit 0; }
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT INT TERM
sed -e "s|/tmp/openclaw-|$WORK/openclaw-|g" -e "s|/var/run/openclaw-|$WORK/openclaw-|g" \
	"$ROOT/luasrc/openclaw/jobs.lua" > "$WORK/jobs.lua"
"$LUA" - "$WORK" <<'LUA'
local dir = arg[1]
local function write(path, data)
	local f = assert(io.open(dir .. "/" .. path, "w")); f:write(data); f:close()
end
local function read(path)
	local f = assert(io.open(dir .. "/" .. path)); local data = f:read("*a"); f:close(); return data
end
local fs = {}
fs.stat = function(path, field)
	local pid = path:match("^/proc/(%d+)$")
	if pid then return os.execute("kill -0 " .. pid .. " 2>/dev/null") == 0 and "dir" or nil end
	if field == "mtime" then return os.time() - 60 end
end
fs.mkdir = function(path, mode) assert(mode == "700"); return os.execute("mkdir " .. path .. " 2>/dev/null") == 0 end
fs.rmdir = function(path) return os.execute("rmdir " .. path) == 0 end
package.loaded["nixio.fs"] = fs
package.loaded["luci.sys"] = { call = os.execute }
local jobs = dofile(dir .. "/jobs.lua")
assert(jobs.status("setup") == "idle")
assert(jobs.start("setup", "echo first; sleep 2; exit 7"))
assert(jobs.running())
assert(not jobs.start("plugin", "echo wrong"))
assert(not jobs.start("setup", "echo wrong"))
os.execute("sleep 3")
local state, code = jobs.status("setup")
assert(state == "failed" and code == 7 and read("openclaw-setup.log") == "first\n")
write("openclaw-setup.pid", "999999999")
os.remove(dir .. "/openclaw-setup.exit")
state, code = jobs.status("setup")
assert(state == "failed" and code == 125)
write("openclaw-setup.pid", "2")
write("openclaw-setup.exit", "0\n")
assert(jobs.status("setup") == "success" and not jobs.running())
assert(fs.mkdir(dir .. "/openclaw-maintenance.lock", "700"))
assert(jobs.start("plugin", "echo ready"))
os.execute("sleep 1")
assert(jobs.status("plugin") == "success" and read("openclaw-plugin-upgrade.log") == "ready\n")
print("ok")
LUA
