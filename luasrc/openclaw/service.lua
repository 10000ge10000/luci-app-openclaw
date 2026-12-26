-- 供 LuCI 和 init.d 共用。只凭端口号不能判断服务归属，更不能据此给进程发信号。
local M = {}

local function is_local(host)
	return host == "::1" or host == "[::1]" or host:match("^127%.") ~= nil
end

local function process_role(pid, node)
	if not pid or not pid:match("^%d+$") or tonumber(pid) < 2 then return nil end
	local fs = require "nixio.fs"
	local exe = fs.readlink("/proc/" .. pid .. "/exe")
	if not exe or not node then return nil end
	if exe:gsub(" %(deleted%)$", "") ~= (fs.realpath(node) or node) then return "other" end
	local file = io.open("/proc/" .. pid .. "/cmdline", "rb")
	if not file then return nil end
	local raw = file:read(4096) or ""
	file:close()
	return M.argv_role(raw)
end

function M.argv_role(raw)
	local args = {}
	for a in raw:gmatch("[^%z]+") do args[#args + 1] = a end
	local first = args[1] or ""
	if first:match("^openclaw%-gateway%s*$") then return "gateway" end
	if not (first == "node" or first:match("/node$")) then return "other" end
	if args[2] == "/usr/share/openclaw/web-pty.js" then return "pty" end
	if args[3] == "gateway" and args[4] == "run" and
		(args[2]:match("/openclaw%.mjs$") or args[2]:match("/openclaw/dist/cli%.js$")) then
		return "gateway"
	end
	return "other"
end

-- ss -lntp 在行首给出 LISTEN，BusyBox netstat 在 peer 字段之后给出 LISTEN。
-- 已知冲突优先于其余状态，防止 IPv4、IPv6 分别被不同进程占用时误判。
function M.parse(text, port, pty_port, role_of)
	local result = { gateway = { state = "none" }, pty = { state = "none" } }
	local order = { none = 0, unknown = 1, running = 2, conflict = 3 }
	local cache = {}
	for row in text:gmatch("[^\n]+") do
		local addr = row:match("^%s*LISTEN%s+%d+%s+%d+%s+(%S+)") or
			row:match("^%s*tcp6?%s+LISTEN%s+%d+%s+%d+%s+(%S+)") or
			row:match("^%s*tcp6?%s+%d+%s+%d+%s+(%S+)%s+%S+%s+LISTEN")
		if addr then
			local host, p = addr:match("^(.*):(%d+)$")
			local name = p == port and "gateway" or p == pty_port and "pty" or nil
			if name then
				local item = result[name]
				local pid = row:match("pid=(%d+)") or row:match("%s(%d+)/")
				if pid and not cache[pid] then cache[pid] = role_of(pid) or "unknown" end
				local role = pid and cache[pid] or "unknown"
				local state = role == name and "running" or role == "unknown" and "unknown" or "conflict"
				if order[state] > order[item.state] then item.state, item.pid = state, pid end
				if not is_local(host) then item.scope = "lan" end
				item.scope = item.scope or "loopback"
			end
		end
	end
	return result
end

function M.inspect(node, port, pty_port)
	local pipe = io.popen("ss -lntp 2>/dev/null || netstat -lntp 2>/dev/null || netstat -lnt 2>/dev/null")
	local text = pipe and pipe:read("*a") or ""
	if pipe then pipe:close() end
	return M.parse(text, port, pty_port, function(pid) return process_role(pid, node) end)
end

-- 输出固定的状态名和数字，供 ash 使用。require 时不执行。
if ... == "listeners" then
	local result = M.inspect(arg[2], arg[3], arg[4])
	print(result.gateway.state, result.gateway.pid or "0", result.pty.state, result.pty.pid or "0")
end

return M
