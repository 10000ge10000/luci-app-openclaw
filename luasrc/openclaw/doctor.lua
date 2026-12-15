-- 解析 `openclaw doctor --lint` 的输出 (只读健康检查，JSON 格式)。
-- 不依赖 LuCI，JSON 解析器由调用方注入，便于在主机上单测。
local M = {}

M.MAX_FINDINGS = 50

local SEVERITIES = { error = true, warning = true, info = true }

-- 键名后允许有引号，覆盖 token=x、token: x 和 JSON 里的 "token":"x"
local SECRET_KEYS = {
	"[Tt][Oo][Kk][Ee][Nn]",
	"[Aa][Pp][Ii][_-]?[Kk][Ee][Yy]",
	"[Ss][Ee][Cc][Rr][Ee][Tt]",
	"[Pp][Aa][Ss][Ss][Ww][Oo][Rr][Dd]",
}

-- 截断后去掉末尾不完整的 UTF-8 字符，避免前端显示乱码
local function utf8_cut(text, limit)
	if #text <= limit then return text end
	text = text:sub(1, limit)
	local i = #text
	while i > 0 and i > #text - 3 do
		local byte = text:byte(i)
		if byte < 0x80 then break end
		if byte >= 0xC0 then
			local need = byte >= 0xF0 and 4 or byte >= 0xE0 and 3 or 2
			if #text - i + 1 < need then text = text:sub(1, i - 1) end
			break
		end
		i = i - 1
	end
	return text
end

local function clean(value, limit)
	local text = tostring(value or "")
	text = text:gsub("\27%][^\7\27]*\7", "")
	text = text:gsub("\27%][^\27]*\27\\", "")
	text = text:gsub("\27%[[%d;?]*[ -/]*[@-~]", "")
	for _, key in ipairs(SECRET_KEYS) do
		text = text:gsub("(" .. key .. "[\"']?%s*[:=]%s*[\"']?)[^%s,;\"']+", "%1[REDACTED]")
	end
	text = text:gsub("([Bb][Ee][Aa][Rr][Ee][Rr]%s+)[^%s,;\"']+", "%1[REDACTED]")
	text = text:gsub("sk%-[%w%-_]+", "sk-[REDACTED]")
	text = text:gsub("[%z\1-\8\11\12\14-\31\127]", "")
	text = text:gsub("^%s+", ""):gsub("%s+$", "")
	return utf8_cut(text, limit or 1000)
end
M.clean = clean

-- 旧版核心没有 --lint，CLI 会报 does not recognize option / unknown option
function M.is_unsupported(output)
	local text = tostring(output or ""):lower()
	return text:find("does not recognize option", 1, true) ~= nil
		or text:find("unknown option", 1, true) ~= nil
end

local function decode_report(text, json_parse)
	local first = text:find("{", 1, true)
	local last
	for i = #text, 1, -1 do
		if text:sub(i, i) == "}" then last = i; break end
	end
	if not first or not last or last < first then return nil end
	local ok_parse, data = pcall(json_parse, text:sub(first, last))
	if ok_parse and type(data) == "table" and type(data.findings) == "table" then
		return data
	end
	return nil
end

-- stdout 是 lint 的 JSON 输出，stderr 只在解析失败时用来判断原因
-- 返回 report 或 nil, error_code, message
-- report = { ok = bool, checks_run = n, findings = { {severity, check_id, message, fix_hint}, ... }, truncated = bool }
function M.parse_lint(stdout, json_parse, stderr)
	local out = tostring(stdout or "")
	local err = tostring(stderr or "")
	-- 先解析 JSON：检查结果里本身可能出现 "unknown option" 字样，不能据此判成不支持
	local data = decode_report(out, json_parse)
	if not data then
		if M.is_unsupported(out .. "\n" .. err) then
			return nil, "DOCTOR_LINT_UNSUPPORTED", "当前 OpenClaw 核心不支持只读诊断 (doctor --lint)，请升级核心，或在「配置管理」终端里运行健康检查。"
		end
		local detail = clean(err ~= "" and err or out, 600)
		return nil, "DOCTOR_OUTPUT_INVALID", detail ~= "" and ("诊断输出无法解析：" .. detail) or "诊断没有输出结果"
	end

	local findings = {}
	local truncated = false
	for _, item in ipairs(data.findings) do
		if #findings >= M.MAX_FINDINGS then truncated = true; break end
		if type(item) == "table" then
			local severity = tostring(item.severity or ""):lower()
			if not SEVERITIES[severity] then severity = "info" end
			findings[#findings + 1] = {
				severity = severity,
				check_id = clean(item.checkId, 120),
				message = clean(item.message, 1000),
				fix_hint = clean(item.fixHint, 1500),
			}
		end
	end
	return {
		ok = data.ok == true,
		checks_run = tonumber(data.checksRun) or 0,
		findings = findings,
		truncated = truncated,
	}
end

return M
