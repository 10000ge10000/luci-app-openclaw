-- 不读路由器配置，使用独立的 UCI、HTTP、JSON 和文件替身执行真实控制器。
package.path = "./luasrc/?.lua;" .. package.path
local settings = { install_path = "/mnt/example/openclaw", pty_token = "pty-test" }
local form, response, header, config, reads = {}, nil, nil, nil, 0
package.loaded["luci.http"] = {
	formvalue = function(name) return form[name] end,
	prepare_content = function() end,
	header = function(key, value) if key == "Cache-Control" then header = value end end,
	write_json = function(body) response = body end
}
package.loaded["luci.model.uci"] = { cursor = function()
	return { get = function(_, pkg, _, key) assert(pkg == "openclaw"); return settings[key] end }
end }
package.loaded["luci.jsonc"] = { parse = function(raw)
	assert(raw == "fixture")
	if config == false then error("invalid JSON") end
	return config
end }
package.loaded["luci.sys"] = { exec = function() return "" end }
local real_open = io.open
io.open = function(path)
	if path == "/mnt/example/openclaw/data/.openclaw/openclaw.json" then
		reads = reads + 1
		return { read = function() return "fixture" end, close = function() end }
	end
end
dofile("luasrc/controller/openclaw.lua")
local controller = require "luci.controller.openclaw"
local function check_token(expected)
	response, header = nil, nil
	controller.action_get_token()
	assert(header == "no-store" and response.token == expected and response.pty_token == "pty-test")
end
config = { channels = { discord = { token = "channel-test" } }, gateway = { auth = { token = "gateway-test" } } }
check_token("gateway-test")
assert(reads == 1)
settings.token = "uci-test"
check_token("uci-test")
assert(reads == 1)
settings.token = ""
config.gateway.auth.token = nil
check_token("")
config.gateway.auth.token = { source = "env" }
check_token("")
config = false
check_token("")
settings.install_path = "relative"
check_token("")
assert(reads == 4)
settings.token = "gateway-fixture"
form.purpose = "gateway"
controller.action_get_token()
assert(response.token == settings.token and response.pty_token == nil)
form.purpose = "pty"
controller.action_get_token()
assert(response.pty_token == settings.pty_token and response.token == nil)
form.purpose = "other"
controller.action_get_token()
assert(response.token == nil and response.pty_token == nil)
form.purpose = nil
-- 不允许路径别名和目录内部的挂载点进入删除步骤。
settings.install_path = "/mnt/usb"
local actual = "/mnt/else/openclaw"
nixio = { fs = { realpath = function() return actual end, dir = function() return nil end } }
local jobs = require "openclaw.jobs"
local called = {}
jobs.running = function() return false end
jobs.start = function(name, command) called[#called + 1] = {name, command}; return true end
form = { action = "setup", install_path = "/mnt/../opt", channel = "latest" }
controller.action_service_ctl()
assert(response.status == "error" and #called == 0)
form.install_path = "/mnt/usb/openclaw"
controller.action_service_ctl()
assert(response.status == "ok" and called[1][1] == "setup")
assert(called[1][2]:find("install_path='/mnt/usb'", 1, true))
form = { action = "upgrade", version = "stable" }
controller.action_service_ctl()
assert(called[2][2]:find("/usr/bin/openclaw-env upgrade", 1, true))
form = { version = "2.3.9" }
controller.action_plugin_upgrade()
assert(response.status == "ok" and called[3][1] == "plugin")
jobs.running = function() return true end
controller.action_plugin_upgrade()
assert(response.status == "error" and #called == 3)
controller.action_uninstall()
assert(response.status == "error" and response.message:find("升级"))
jobs.running = function() return false end
controller.action_uninstall()
assert(response.status == "error" and response.message:find("符号链接"))
actual = "/mnt/usb/openclaw"
io.open = function(path)
	assert(path == "/proc/mounts")
	return { lines = function() return ("tmpfs /mnt/usb/openclaw/data tmpfs rw 0 0"):gmatch(".+") end, close = function() end }
end
controller.action_uninstall()
assert(response.status == "error" and response.message:find("挂载点"))
io.open = real_open
print("ok")
