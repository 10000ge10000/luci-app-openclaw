package.path = "./luasrc/?.lua;./luasrc/?/?.lua;" .. package.path

local doctor = require "openclaw.doctor"

local function assert_equal(actual, expected, message)
	if actual ~= expected then
		error((message or "values differ") .. ": expected=" .. tostring(expected) .. " actual=" .. tostring(actual))
	end
end

-- 主机上没有 luci.jsonc：按输入返回预置结构，同时记录解析器实际收到的文本
local last_input
local fixtures = {}
local function decoder(text)
	last_input = text
	local value = fixtures[text]
	if value == nil then error("unexpected json: " .. text) end
	return value
end

-- 1. 前面混有日志行的 lint 输出：只把 JSON 对象交给解析器，字段被规整与清洗
local lint_json = '{"ok":false,"checksRun":37,"findings":[1]}'
fixtures[lint_json] = {
	ok = false,
	checksRun = 37,
	findings = {
		{ checkId = "core/doctor/security", severity = "WARNING", message = "Gateway bound to \"lan\"", fixHint = "Example: ssh -N -L 18789:127.0.0.1:18789 user@host" },
		{ checkId = "core/x", severity = "error", message = "bad token=abc123secret here", fixHint = "open http://h:18789/#token=deadbeef now; apiKey: sk-live-1" },
		{ checkId = "core/y", severity = "weird", message = "\27[33mcolored\27[39m" },
	},
}
local report, code = doctor.parse_lint("[plugins] loading...\n" .. lint_json .. "\n", decoder)
assert_equal(code, nil, "valid lint output should not error")
assert_equal(last_input, lint_json, "only the JSON object should reach the parser")
assert_equal(report.ok, false, "ok flag")
assert_equal(report.checks_run, 37, "checksRun")
assert_equal(#report.findings, 3, "finding count")
assert_equal(report.findings[1].severity, "warning", "severity is lower-cased")
assert_equal(report.findings[1].check_id, "core/doctor/security", "check id")
assert_equal(report.findings[3].severity, "info", "unknown severity falls back to info")
assert_equal(report.findings[3].message, "colored", "ANSI escapes are stripped")
assert_equal(report.findings[3].fix_hint, "", "missing fixHint becomes empty string")
assert(not report.findings[2].message:find("abc123secret", 1, true), "token value in message must be redacted")
assert(not report.findings[2].fix_hint:find("deadbeef", 1, true), "#token fragment must be redacted")
assert(not report.findings[2].fix_hint:find("sk-live-1", 1, true), "apiKey value must be redacted")
assert_equal(report.truncated, false, "short list is not truncated")

-- 2. 旧核心不认识 --lint (报错可能在 stdout 也可能在 stderr)
report, code = doctor.parse_lint('OpenClaw does not recognize option "--lint".\nTry: openclaw doctor --help', decoder)
assert_equal(report, nil, "unsupported option should fail")
assert_equal(code, "DOCTOR_LINT_UNSUPPORTED", "unsupported error code")
report, code = doctor.parse_lint("", decoder, "error: unknown option '--lint'")
assert_equal(code, "DOCTOR_LINT_UNSUPPORTED", "unsupported reported on stderr")

-- 2b. 检查结果本身提到 unknown option 时仍按正常结果解析
local mention_json = '{"ok":false,"findings":[2]}'
fixtures[mention_json] = { ok = false, findings = { { severity = "error", message = "Unknown option 'foo' in gateway config" } } }
report, code = doctor.parse_lint(mention_json, decoder, "")
assert_equal(code, nil, "a finding that mentions unknown option is not an unsupported CLI")
assert_equal(#report.findings, 1, "finding mentioning unknown option is kept")

-- 2c. stderr 的日志带花括号也不影响 stdout 的 JSON
report, code = doctor.parse_lint(mention_json, decoder, "(node:1) Warning {code: 'X'}")
assert_equal(code, nil, "stderr noise must not break parsing")

-- 2d. 脱敏覆盖 JSON 写法、Bearer、sk- 前缀、password/secret
local secret_json = '{"findings":[3]}'
fixtures[secret_json] = { findings = { {
	severity = "warning",
	message = 'cfg {"token":"jsontok123","apiKey": "abckey456"} password=pw789 secret: sec000',
	fixHint = "curl -H 'Authorization: Bearer bear111' ; key sk-proj-zzz999",
} } }
report = doctor.parse_lint(secret_json, decoder)
for _, leaked in ipairs({ "jsontok123", "abckey456", "pw789", "sec000", "bear111", "zzz999" }) do
	local f = report.findings[1]
	assert(not (f.message .. f.fix_hint):find(leaked, 1, true), "secret must be redacted: " .. leaked)
end

-- 2e. 截断不能留下半个 UTF-8 字符
local cut = doctor.clean(string.rep("诊", 10), 8)
assert_equal(cut, "诊诊", "UTF-8 cut keeps whole characters")
assert_equal(doctor.clean("\27]8;;http://x\7link\27]8;;\7", 50), "link", "OSC hyperlinks are stripped")

-- 3. 没有 JSON
report, code = doctor.parse_lint("Error: config file is not valid JSON", decoder)
assert_equal(report, nil, "plain text should fail")
assert_equal(code, "DOCTOR_OUTPUT_INVALID", "plain text error code")
report, code = doctor.parse_lint("", decoder)
assert_equal(code, "DOCTOR_OUTPUT_INVALID", "empty output error code")

-- 4. 解析器抛错 / 结构不对
report, code = doctor.parse_lint('{"broken":', decoder)
assert_equal(code, "DOCTOR_OUTPUT_INVALID", "unbalanced braces error code")
fixtures['{"findings":"x"}'] = { findings = "x" }
report, code = doctor.parse_lint('{"findings":"x"}', decoder)
assert_equal(code, "DOCTOR_OUTPUT_INVALID", "non-array findings error code")
report, code = doctor.parse_lint('{"unexpected":1}', decoder)
assert_equal(code, "DOCTOR_OUTPUT_INVALID", "decoder error is caught")

-- 5. 无发现
fixtures['{"ok":true,"checksRun":12,"findings":[]}'] = { ok = true, checksRun = 12, findings = {} }
report = doctor.parse_lint('{"ok":true,"checksRun":12,"findings":[]}', decoder)
assert_equal(report.ok, true, "clean report ok")
assert_equal(#report.findings, 0, "clean report has no findings")

-- 6. 条目过多时截断
local many = {}
for i = 1, doctor.MAX_FINDINGS + 5 do many[i] = { severity = "info", message = "m" .. i } end
fixtures['{"findings":"many"}'] = { findings = many }
report = doctor.parse_lint('{"findings":"many"}', decoder)
assert_equal(#report.findings, doctor.MAX_FINDINGS, "findings are capped")
assert_equal(report.truncated, true, "capped list is flagged")

print("ok")
