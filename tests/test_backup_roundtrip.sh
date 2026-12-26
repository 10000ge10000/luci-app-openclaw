#!/bin/sh
# 将真实控制器的上传、停止前检查、候选目录切换跑在临时目录。
# 路由器上可指定两个上游 CLI 实际生成的归档作为额外输入。
set -eu
LUA=$(command -v lua5.1 || command -v lua || true)
[ -n "$LUA" ] || { echo "SKIP: no Lua"; exit 0; }
WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT INT TERM
WORK=$(cd "$WORK" && pwd -P)
mkdir -p "$WORK/fixture/root/payload/posix/opt/openclaw/data/.openclaw/state" "$WORK/data/.openclaw/state" "$WORK/data/.openclaw/workspace" "$WORK/data/backups"
SRC="$WORK/fixture/root/payload/posix/opt/openclaw/data/.openclaw"
printf '{}' > "$WORK/fixture/root/manifest.json"
printf '{"sample":"old"}' > "$WORK/data/.openclaw/openclaw.json"
printf 'old-db' > "$WORK/data/.openclaw/state/test.sqlite"
printf 'pending' > "$WORK/data/.openclaw/state/test.sqlite-wal"
printf 'keep' > "$WORK/data/.openclaw/workspace/stays"
export COPYFILE_DISABLE=1
archive() { ( cd "$WORK/fixture" && tar czf "$WORK/$1.tgz" root ); }
printf '{"sample":"full"}' > "$SRC/openclaw.json"
printf 'new-db' > "$SRC/state/test.sqlite"
archive full
printf 'matching' > "$SRC/state/test.sqlite-wal"
archive withwal
rm "$SRC/state/test.sqlite-wal"
rm "$SRC/state/test.sqlite"
rmdir "$SRC/state"
printf '{"sample":"config"}' > "$SRC/openclaw.json"
archive config
printf '[]' > "$SRC/openclaw.json"
archive invalid
for type in full config invalid withwal; do
	openssl base64 -A -in "$WORK/$type.tgz" -out "$WORK/$type.b64"
done
head -c "$(( $(wc -c < "$WORK/full.tgz") - 8 ))" "$WORK/full.tgz" > "$WORK/truncated.tgz"
openssl base64 -A -in "$WORK/truncated.tgz" -out "$WORK/truncated.b64"
# 上传临时文件重定向到本测试目录，不能触碰真实会话。
sed "s|/tmp/openclaw-backup-upload-|$WORK/openclaw-backup-upload-|g" luasrc/controller/openclaw.lua > "$WORK/controller.lua"
"$LUA" - "$WORK" "$@" <<'LUA'
package.path = "./luasrc/?.lua;" .. package.path
local root = arg[1]
local state = root .. "/data/.openclaw"
local paths = require "openclaw.paths"
local q = paths.shellquote
paths.derive_paths = function() return {oc_root=root} end
local function read(p)
	local f = assert(io.open(p, "rb")); local s = f:read("*a"); f:close(); return s
end
local function write(p,data)
	local f = assert(io.open(p,"wb")); assert(f:write(data)); assert(f:close())
end
local function output(cmd)
	local f = assert(io.popen(cmd)); local s = f:read("*a"); f:close(); return s
end
local function stat(p,field)
	if os.execute("test -d " .. q(p)) == 0 then return field and "dir" or {type="dir"} end
	local f = io.open(p,"rb"); if not f then return nil end
	local data = { type="reg", size=f:seek("end"), mtime=1 }; f:close()
	if field then return data[field] end
	return data
end
local ok, fs = pcall(require, "nixio.fs")
if not ok then
	fs = { stat=stat, lstat=stat, realpath=function(p) return p end,
		mkdir=function(p,mode) assert(mode=="700"); return os.execute("mkdir " .. q(p))==0 end,
		dir=function(p)
			if p == "/proc" or stat(p,"type") ~= "dir" then return nil end
			return output("ls -A1 " .. q(p)):gmatch("[^\n]+")
		end }
	package.loaded["nixio.fs"] = fs
end
nixio = { fs=fs }
if not pcall(require,"luci.jsonc") then
	package.loaded["luci.jsonc"] = { parse=function(s) return s:match("^%{.*%}$") and {} or nil end }
end
local io_open = io.open
io.open = function(p,mode)
	if p == "/proc/mounts" then return io_open("/dev/null","r") end
	return io_open(p,mode)
end
local form, reply, stops, starts = {}, nil, 0, 0
package.loaded["openclaw.jobs"] = {running=function() return false end}
package.loaded["luci.model.uci"] = {cursor=function() return {get=function() return "/opt" end} end}
package.loaded["luci.http"] = {
	formvalue=function(k) return form[k] end, prepare_content=function() end,
	write_json=function(t) reply=t end
}
local function allow(cmd)
	assert(cmd:find(root,1,true), "拒绝非测试目录命令：" .. cmd)
	assert(not cmd:find("/etc/init.d/",1,true))
end
package.loaded["luci.sys"] = {
	call=function(cmd)
		if cmd:find("^/etc/init.d/openclaw running") then return 0 end
		if cmd:find("^/etc/init.d/openclaw stop") then stops=stops+1; return 0 end
		allow(cmd); return os.execute(cmd)
	end,
	exec=function(cmd)
		if cmd:find("^/etc/init.d/openclaw start") then starts=starts+1; return "" end
		if cmd:find("openclaw-permissions.sh",1,true) or cmd:find("^find /tmp") then return "" end
		if cmd:find("^openssl rand") then return output(cmd) end
		if cmd:find('backup verify', 1, true) then return "mock failed\n__OC_RC=9" end
		allow(cmd); return output(cmd)
	end
}
dofile(root .. "/controller.lua")
local ctl = require "luci.controller.openclaw"
local function call(t,expected)
	form,reply=t,nil
	ctl.action_backup()
	assert(reply and reply.status==expected, t.action .. " " .. tostring(reply and reply.message))
	return reply
end
local function upload(kind,expected,extra)
	local size = #read(root.."/"..kind..".tgz")
	local id = call({action="upload_begin",size=tostring(size+(extra or 0))},"ok").upload_id
	local data = read(root.."/"..kind..".b64")
	call({action="upload_chunk",upload_id=id,offset=1,data=data},"error")
	call({action="upload_chunk",upload_id=id,offset=0,data=data},"ok")
	return call({action="upload_finish",upload_id=id},expected).filename
end
upload("truncated","error")
upload("config","error",1)
local bad = upload("invalid","ok")
call({action="restore",file=bad},"error")
local local_bad = "truncated-openclaw-backup.tar.gz"
write(root.."/data/backups/"..local_bad, read(root.."/truncated.tgz"))
call({action="restore",file=local_bad},"error")
assert(stops==0 and read(state.."/state/test.sqlite-wal")=="pending")
local cfg = upload("config","ok")
assert(cfg ~= upload("config","ok"))
call({action="restore",file=cfg},"ok")
assert(read(state.."/openclaw.json"):find("config") and read(state.."/openclaw.json.pre-restore"):find("old"))
assert(read(state.."/state/test.sqlite-wal")=="pending")
local full = upload("full","ok")
local rename = os.rename
os.rename = function(a,b) if (a:match("/next$") or a:match("/copy$")) and b==state then return nil,"test" end;return rename(a,b) end
call({action="restore",file=full},"error")
os.rename=rename
assert(read(state.."/state/test.sqlite")=="old-db" and read(state.."/state/test.sqlite-wal")=="pending")
call({action="restore",file=full},"ok")
assert(read(state.."/openclaw.json"):find("full") and read(state.."/openclaw.json.pre-restore"):find("config"))
assert(read(state.."/state/test.sqlite")=="new-db" and not fs.stat(state.."/state/test.sqlite-wal"))
assert(read(state.."/workspace/stays")=="keep" and starts==3 and stops==3)
call({action="restore",file=upload("withwal","ok")},"ok")
assert(read(state.."/state/test.sqlite-wal")=="matching")
for i=2,#arg do
	local name="cli-" .. i .. "-uploaded-openclaw-backup.tar.gz"
	write(root .. "/data/backups/" .. name, read(arg[i]))
	call({action="restore", file=name},"ok")
	assert(read(state.."/workspace/stays")=="keep")
end
assert(output("find " .. q(root) .. " -name '.restore.*' -o -name '*.part*'")=="")
assert(os.execute("mkdir -p " .. q(root.."/global/lib/node_modules/openclaw"))==0)
write(root .. "/global/lib/node_modules/openclaw/openclaw.mjs","")
call({action="verify"},"error")
print("ok")
LUA
