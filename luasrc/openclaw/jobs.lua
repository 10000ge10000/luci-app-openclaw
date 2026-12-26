-- LuCI 的安装与升级共享一把锁。日志及退出码仍沿用旧路径，兼容升级前打开的页面。
local M = {}
local lock = "/var/run/openclaw-maintenance.lock"
local prefixes = { setup = "/tmp/openclaw-setup", plugin = "/tmp/openclaw-plugin-upgrade" }

local function number_file(path)
	local f = io.open(path, "r")
	if not f then return nil end
	local value = f:read(32)
	f:close()
	return tonumber((value or ""):match("^%s*(%d+)%s*$"))
end

function M.status(name)
	local prefix = assert(prefixes[name])
	-- Linux 会重复分配 PID。退出码优先，不能让完成的任务挡住下一次升级。
	local code = number_file(prefix .. ".exit")
	if code then return code == 0 and "success" or "failed", code end
	local pid = number_file(prefix .. ".pid")
	if not pid then return "idle", -1 end
	if pid > 1 and require("nixio.fs").stat("/proc/" .. pid, "type") then return "running", -1 end
	return "failed", 125
end

function M.running()
	return M.status("setup") == "running" or M.status("plugin") == "running"
end

function M.start(name, command)
	local fs = require "nixio.fs"
	local prefix = assert(prefixes[name])
	local busy = "安装或升级正在进行，请等待当前任务结束。"
	if M.running() then return nil, busy end
	if not fs.mkdir(lock, "700") then
		-- 创建目录到写入 PID 之间不能抢锁。只回收任务已消失的陈旧空目录。
		local stamp = fs.stat(lock, "mtime")
		if not stamp or os.time() - stamp < 30 or M.running() or not fs.rmdir(lock) or not fs.mkdir(lock, "700") then
			return nil, busy
		end
	end
	-- 关闭继承的 HTTP 文件描述符，避免 LuCI 一直等到子进程结束。
	local cmd = "umask 077; rm -f " .. prefix .. ".pid " .. prefix .. ".exit " .. prefix .. ".log || exit 1; " ..
		": > " .. prefix .. ".log || exit 1; " ..
		"( ( umask 022; " .. command .. " ); rc=$?; echo $rc > " .. prefix .. ".exit; rmdir " .. lock ..
		" ) </dev/null >>" .. prefix .. ".log 2>&1 & echo $! > " .. prefix .. ".pid"
	if require("luci.sys").call(cmd) ~= 0 then
		fs.rmdir(lock)
		return nil, "后台任务启动失败，请检查临时目录和可用空间。"
	end
	return true
end

return M
