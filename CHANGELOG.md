# Changelog

本项目所有重大变更都将记录在此文件中。

格式基于 [Keep a Changelog](https://keepachangelog.com/zh-CN/1.0.0/)。

## [2.4.0] - 2026-12-26

**只更新管理插件，现有核心和 Node.js 会保留。** 这次优先处理了控制台拒绝连接、安装误报依赖缺失，以及启动失败后看不出原因的问题。

### 安装和启动

- [#108](https://github.com/10000ge10000/luci-app-openclaw/issues/108) 修复启动脚本可能返回成功却没把端口和绑定方式写入 `openclaw.json` 的问题。控制台按实际监听情况给出直连或 SSH 隧道入口，隧道和自定义 HTTPS 地址不附带 Token。
- `.run` 识别 opkg 和 apk，按需补装依赖，复查失败会停止。插件升级保留自定义路径、版本锁定和其他 UCI 选项。LuCI 在线更新执行前核对 GitHub 发布包 SHA256。
- [#114](https://github.com/10000ge10000/luci-app-openclaw/issues/114) 增加只读命令 `/etc/init.d/openclaw check_exec`，可直接检查服务账号能否运行 Node.js。已在 Kwrt 复现并修正一种触发 127 的目录权限问题，原帖 LEDE 设备仍待复测。
- 端口被其他进程占用时给出提示。升级时由 procd 判断是否重载配置终端，不再只凭端口或 PID 结束进程。

### 核心、模型和备份

- 默认通道更新为 `2026.11.35`，`latest` 通道为 `2026.12.21`，推荐 Node.js `24.24.0`。升级前请备份并检查安装分区，在线初装至少需要 2 GiB 可用空间，升级核心至少需要 1 GiB，另给备份和插件留空间。
- [#109](https://github.com/10000ge10000/luci-app-openclaw/issues/109) 新 Node.js 通过架构、版本、Unicode 和 npm 检查后才替换旧版。[#113](https://github.com/10000ge10000/luci-app-openclaw/issues/113) 核心包分块校验，预检只解出清单和两份脚本，降低临时分区占用。
- 修复新版核心安装微信和部分模型插件时的 npm 来源识别问题。模型菜单按核心版本显示默认值，微信安装后核实运行时渠道是否已加载。
- [#111](https://github.com/10000ge10000/luci-app-openclaw/issues/111) 备份上传会检查完整长度。恢复前先检查、解压和解析配置，失败时保留原数据。恢复工作区时保留归档里没有的本地文件。

### 实测范围

Kwrt x86_64 真机完成插件升级、重启、LuCI 页面与终端连接验证。OpenWrt 24.10.8 和 25.12.7 在独立根文件系统中验证安装。两版核心在隔离目录启动并通过健康检查。模型配置使用占位凭据，未实测付费请求、微信扫码收发或 ARM64 真机。详见[验收记录](https://github.com/10000ge10000/luci-app-openclaw/blob/v2.4.0/docs/RELEASE_CHECK_2.4.0.md)。

## [2.3.2] - 2026-12-15

基于 v2.3.1，OpenClaw 默认版本仍为 `2026.9.36`，Node.js 仍为 `24.22.2`。

### 新增

- **LuCI 诊断按钮（[#114](https://github.com/10000ge10000/luci-app-openclaw/issues/114)）**：基本设置的快捷操作里新增「🩺 诊断」，以 openclaw 用户在后台运行 `openclaw doctor --lint`。这个命令只读，按条列出发现的问题和官方处理建议。显示前会把常见写法的 token、API Key、密码、`Bearer` 凭据和 `sk-` 开头的密钥替换掉，但不保证覆盖所有格式，贴到 Issue 前请再看一眼。核心不支持 `--lint` 时会给出提示。
- **一键修复**：诊断面板里的「🛠️ 修复」会先弹窗确认，然后删除启动脚本的 doctor 版本标记并重启服务，让启动脚本以 openclaw 用户执行 `doctor --fix`，并照常完成配置校验、权限修正和 token 同步，网关恢复后自动再诊断一次。修复流程用的是启动脚本里现成的那一套，控制器不直接执行 `doctor --fix`。以下情况会拒绝修复：正在安装或升级（包括从 SSH 手动执行的），服务已禁用（此时启动脚本不会执行 doctor --fix），上一次修复还没结束。

### 修复

- **网关只监听本机时打不开控制台（[#108](https://github.com/10000ge10000/luci-app-openclaw/issues/108)）**：绑定模式为 `loopback` 时网关只监听 `127.0.0.1` 和 `::1`，「打开控制台」访问的 `路由器IP:端口` 必然被拒绝，页面上却没有任何提示。现在「Web 控制台」页会说明原因，给出按当前地址和端口生成的 SSH 隧道命令，并说明不需要把绑定改成 `lan`。配置了 HTTPS 控制台地址时不显示这条提示。
- **「检测升级」不断占用磁盘**：查询上游版本时 `npm view openclaw dist-tags` 会把 openclaw 的完整包元数据（约 28MB）写进 npm 缓存。2.3.1 把缓存移到了安装目录，但只在安装和升级结束后清理，于是每次上游发布新版本后点「检测升级」，缓存就多一份。测试机上两周累积了 52MB。版本查询改用一次性缓存目录，查完即删；升级插件时会清掉已经留下的缓存，正在安装或升级时跳过。

### 验证情况

- x86_64 Kwrt 25.12 测试机，v2.3.1 + OpenClaw `2026.9.36`：
  - **loopback 提示**：把 `bind` 切到 `loopback` 后，`netstat` 结果与 #108 一致，直连端口被拒，页面提示和隧道命令正确；切回 `lan` 后提示消失。
  - **诊断**：检查 37 项，耗时约 13 秒，运行前后没有任何文件被改动，结果与命令行一致。
  - **修复**：从点击到自动重新诊断约 100 秒。日志显示 `doctor --fix` 和配置迁移完成，版本标记已重写，UCI 与 JSON 的 token 一致，文件属主仍为 openclaw。
  - **缓存**：旧版查询后缓存保持 52MB；新版查询后不留缓存，可用空间不变，上游版本照常查到。
- **未验证**：
  - 诊断按钮和 loopback 提示只在 ucode 版 LuCI 上实际点过，Lua 版 LuCI（OpenWrt 22.03 及更早）只做了渲染和语法检查。
  - 没有在比 `2026.9.36` 更旧的核心上实测「不支持 `--lint`」的提示，只用 CLI 的未知参数报错验证了判断逻辑。
  - 低性能 ARM 设备上诊断的耗时没有实测，超时设为 150 秒。

### 社区贡献与致谢

- [@keyboydg](https://github.com/keyboydg)：在 [#114](https://github.com/10000ge10000/luci-app-openclaw/issues/114) 建议增加 doctor / doctor --fix 入口，这次做了。
- [@pbclaodentm](https://github.com/pbclaodentm)：在 [#108](https://github.com/10000ge10000/luci-app-openclaw/issues/108) 持续反馈，并贴出 `netstat` 和 UCI 绑定配置，确认了网关只监听本机这一原因。

## [2.3.1] - 2026-12-11

基于 v2.3.0 的修复版本，OpenClaw 默认版本仍为 `2026.9.36`，Node.js 仍为 `24.22.2`。

### 修复

- **完整备份无法下载（[#111](https://github.com/10000ge10000/luci-app-openclaw/issues/111)、[#115](https://github.com/10000ge10000/luci-app-openclaw/issues/115)、[#116](https://github.com/10000ge10000/luci-app-openclaw/pull/116)）**：备份列表的「恢复 / 下载 / 删除」按钮缺少 `type="button"`，在 LuCI 表单里会被当成提交按钮，点击后页面刷新，正在进行的下载被中断。配置备份只有几 KB，通常赶在刷新前完成；完整备份几乎每次都失败。
- **完整备份越做越大（[#116](https://github.com/10000ge10000/luci-app-openclaw/pull/116)）**：LuCI 把备份放在状态目录 `.openclaw/backups` 里，每次完整备份都会把之前的备份一起打包，体积成倍增长（实测 52KB → 104KB → 206KB），恢复时旧备份也会被写回。备份目录改为 `data/backups`，与升级前备份和终端菜单一致，旧目录里的备份会自动迁移过去。
- **升级后完整备份报 `Unsafe fallback OpenClaw temp dir`（[#116](https://github.com/10000ge10000/luci-app-openclaw/pull/116)）**：LuCI 以 root 运行备份命令，会在 `data/.cache` 下留下 `openclaw-0` 目录；之后安装或升级运行环境时 `data` 被整体改为 openclaw 属主，root 再做完整备份就会失败。备份和校验改为以 openclaw 用户运行，并设置 `TMPDIR`。上传的备份和旧目录迁来的备份属于 root，校验前会一并改为 openclaw 属主，否则 `backup verify` 读不到。
- **恢复完整备份后网关无法启动**：备份里只有 SQLite 主库文件，旧数据库停止时留下的 `-wal` / `-shm` 仍在目录里，SQLite 打开时把旧日志回放到恢复出的库上，报 `database disk image is malformed`，网关反复崩溃。恢复时会先删除这些文件再解压。
- **大备份下载占用内存（[#116](https://github.com/10000ge10000/luci-app-openclaw/pull/116)）**：OpenWrt 23.05 之后的 LuCI 会把 Lua 接口的整个输出先缓存在内存里再发送。下载改为直接写出，并带上 `Content-Length`。
- **旧版 LuCI 上上传较大备份失败（[#116](https://github.com/10000ge10000/luci-app-openclaw/pull/116)）**：上传分块为 256KB，Lua 版 LuCI 的表单上限是 100KB，改为 64KB。ucode 版 LuCI 的上限是 20MB，不受影响。
- **状态页「运行时间」一直显示 `-`（[#117](https://github.com/10000ge10000/luci-app-openclaw/pull/117)）**：运行时间依赖 `stat` 命令，OpenWrt 默认的 BusyBox 不带它。现在直接读取 `/proc/uptime` 和 `/proc/<pid>/stat` 计算，`/etc/init.d/openclaw status_service` 同样改了。
- **网关启动失败，退出码 127（[#114](https://github.com/10000ge10000/luci-app-openclaw/issues/114)）**：网关以 openclaw 用户运行。安装路径上任何一级目录不允许其他用户进入时（例如 `/opt` 或挂载点权限为 700），procd 无法启动 Node，只记下退出码 127，日志里没有原因。配置终端以 root 运行，所以仍显示「监听中」。现在启动前会为这类目录补上「其他用户可进入」权限（`o+x`，不能列目录），并以 openclaw 用户试运行一次 Node，失败时把原因写进系统日志。状态页遇到 127 会提示可能的原因。
- **停止服务会误杀无关进程**：停止和重启时用 `pgrep -f "openclaw.*gateway.*run"` 查找网关，只要命令行里含这几个词就会被结束，例如正在执行 `logread | grep` 的终端，或者 LuCI 状态页轮询时的命令。现在逐个核对进程的启动参数，只结束真正的网关进程。LuCI 控制器和回滚脚本里的同类写法也一起改了。
- **安装时 npm 缓存写满根分区**：npm 默认把缓存放在 `/root/.npm`，一次安装约 350MB，位于根分区。根分区小、安装路径在外接硬盘的设备会因此报 `ENOSPC`。缓存改放到安装路径所在分区，安装或升级结束后删除。
- **批准设备配对成功时仍返回 `error_code`**：接口在成功时也带着 `APPROVAL_FAILED`，前端没有使用这个字段，不影响界面显示。

### 验证情况

- x86_64 Kwrt 25.12 测试机，从 v2.3.0 正式安装包和全新运行环境开始：复现了下载中断、备份体积翻倍、临时目录报错、恢复后 SQLite 损坏和退出码 127，修复后逐项复测通过。另外跑通了 5 个分块的上传、40MB 文件的流式下载，以及恢复完整备份后网关重新就绪。
- [#108](https://github.com/10000ge10000/luci-app-openclaw/issues/108) 反馈的「新窗口打开控制台后待配对设备一直是 0」在这台测试机上没有复现：局域网 HTTP 访问时控制台能正常生成配对请求，LuCI 能列出并批准，批准后浏览器自动连上控制台。
- **未验证**：没有在 LEDE 固件上验证 #114，127 的原因是按现象推断的，目前确认的只是目录权限这一种。npm 缓存位置的改动只做了单元测试，并确认 npm 读取到了新的缓存路径；测试机磁盘只有 1.6GB，装不下第二份运行环境，没有完整跑一次安装。没有在 Lua 版 LuCI（OpenWrt 22.03 及更早）上验证上传分块和下载回退。

### 社区贡献与致谢

- [@nuo12138](https://github.com/nuo12138)：提交 [#115](https://github.com/10000ge10000/luci-app-openclaw/issues/115)、[#116](https://github.com/10000ge10000/luci-app-openclaw/pull/116)、[#117](https://github.com/10000ge10000/luci-app-openclaw/pull/117)，找到了按钮提交、备份递归、root 临时目录和 `stat` 缺失四个问题并给出修复。PR 的提交按原作者合入，在此基础上补了备份属主和测试。还报告了 [#114](https://github.com/10000ge10000/luci-app-openclaw/issues/114)。
- [@keyboydg](https://github.com/keyboydg)：在 [#111](https://github.com/10000ge10000/luci-app-openclaw/issues/111) 提出备份下载与恢复的需求，在 [#114](https://github.com/10000ge10000/luci-app-openclaw/issues/114) 建议在 LuCI 增加 doctor 入口。doctor 入口这次还没有做。

## [2.3.0] - 2026-11-02

基于 v2.2.3。默认 OpenClaw 从 `2026.9.1` 升级到 `2026.9.36`，Node.js 从 22 升级到 24，模型配置菜单整体重写。

### 升级前请了解

- **Node.js 要求变了。** `2026.9.34` 起 OpenClaw 要求 `>=24.22.1 <25 || >=26.12.1`。升级核心时会先把 Node.js 升到 `24.22.2`，新运行时校验通过后才替换旧目录，失败时原安装不变。`24.22.2` 也满足 `2026.9.1` 的要求，所以只升级插件不升级核心时，现有的 Node 22 + `2026.9.1` 可以继续运行。
- **默认不再安装未验证版本。** 想用上游最新版，需要在高级选项里明确勾选，或设置 `OC_ALLOW_UNVERIFIED=1`。
- **核心升级后磁盘占用变大。** `2026.9.36` 解压后约 390MB，`2026.9.1` 约 175MB。
- **微信插件要求变了。** 旧插件在新核心上能装上，`plugins list` 也显示 `loaded`，渠道却会反复崩溃。升级核心时，如果微信已启用且插件低于该版本的要求，会自动升到 `2.4.10`，结果写在升级报告的 `WECHAT:` 一行。如果这一行是 `failed`，核心升级仍算成功，请到 LuCI 微信页面重新安装插件。
- **Control UI 改走设备配对。** 上游已退役 `gateway.controlUi.dangerouslyDisableDeviceAuth`，Doctor 会删除它，首次打开控制台需要按正常流程配对设备。
- **工作区文件会被官方迁移改动。** `TOOLS.md` 合并进 `AGENTS.md`，未改动过的 `HEARTBEAT.md` 模板会被移除，`auth-profiles.json` 和会话文件迁入 SQLite。升级前的备份归档保留在 `data/backups`。

### 新增

- **发布通道与版本锁定**：可在 `extended-stable`（默认）和 `latest` 之间选择，也可以锁定具体版本。「上游已发布」通过 npm dist-tags 实时查询，「本插件已验证」记录在 `openclaw-compat.json`，两者分开显示。上游有未验证的新版本时只提示，不自动安装。registry 不可达时仍可安装已验证版本。
- **模型配置菜单重写**：分为快速配置、官方 API、订阅套餐与 Coding Plan、聚合平台与自定义 API、本地模型，以及状态查看、默认模型、备用模型、连通性测试、删除凭据的管理功能。交互式菜单和 Shell 菜单共用后端 `oc-providers.js` 与目录 `provider-catalog.json`，按键和文案一致。
- **连通性测试**：发真实请求确认账号能否调用，并区分认证失败、限流、余额不足、超时等状态。Gateway 运行时走 `models.probe`，不中断服务。能查到模型不代表账号有权调用，菜单里有明确说明。
- **模型发现回落**：依次尝试实时列表、`--refresh`、本地缓存。精选模型和手动输入始终可用，并显示真实的失败原因。
- **预放置安装（[#113](https://github.com/10000ge10000/luci-app-openclaw/issues/113)）**：部分厂商闭源内核的固件在大量快速写盘时会被看门狗复位，在线安装因此反复失败。README 新增「预放置安装」说明：在电脑上准备好 Node.js 和 OpenClaw，限速拷贝到位后执行 `openclaw-env setup`。此时 `setup` 只创建系统用户、校验运行时并初始化，不下载、不解压。这是绕过方案，不能修复内核层面的复位。
- **备份下载、上传与恢复（[#111](https://github.com/10000ge10000/luci-app-openclaw/issues/111)）**：备份列表每项新增「下载」按钮，对话框新增「上传备份」。上传采用分块方式，上限 20MB，上传后可在列表中直接恢复。

### 修复

- **旧配置导致 Gateway 拒绝启动**：`2026.9.35` 起配置校验会拒绝未知字段，而插件历史上每次启动都写入已退役的 `gateway.controlUi.allowInsecureAuth`。现在不再写入，新增 `oc-config-fixups.js` 在 Doctor 和 Gateway 之前删除它。
- **Discord Token 可能丢失**：插件一直写 `channels.discord.botToken`，上游字段是 `token`，新版 Doctor 会删除未知键。现在写入正确字段，存量配置自动迁移且保留原值。`gateway.logLevel` 同样迁移到 `logging.level`。
- **凭据写入已退役的文件**：`auth-profiles.json` 已被上游退役，写入会触发 `AUTH_PROFILE_MIGRATION_REQUIRED`。现在只通过官方 CLI 写入 `state/openclaw.sqlite`，重置和恢复出厂也改为逐个登出。
- **恢复出厂时 onboard 一直静默失败**：使用了不存在的 `--tools-profile` 参数，改为与初始化相同的参数。
- **设备配对报 `sh: timeout: not found`（[#110](https://github.com/10000ge10000/luci-app-openclaw/issues/110)）**：部分固件的 BusyBox 没有 `timeout` applet。现在优先用系统 `timeout`，缺失时由内置看门狗兜底，不再需要手动安装 `coreutils-timeout`。
- **Web 控制台显示「拒绝连接」（[#108](https://github.com/10000ge10000/luci-app-openclaw/issues/108)）**：Control UI 固定返回 `X-Frame-Options: DENY`，上游没有关闭它的配置项，2.2.0 起的 iframe 内嵌在任何浏览器里都会被拒绝。改为「在新窗口打开控制台」入口。
- **启动日志出现 `_ensure_critical_config: not found`（[#108](https://github.com/10000ge10000/luci-app-openclaw/issues/108)）**：这两个函数在定义之前就被调用。移除提前调用后行为不变。
- **升级时 npm 报 `Class extends value undefined`（[#109](https://github.com/10000ge10000/luci-app-openclaw/issues/109)）**：这是运行时自带的 npm 损坏的表现，旧版只比较 Node 版本号，用户只能卸载重装。现在升级前先自检 npm 并给出修复指引；在已安装的环境里点「安装运行环境」时，若 npm 自检失败，只重新下载 Node.js，OpenClaw 与数据不变。
- **服务启动或菜单操作可能清空配置**：配置无法解析时（例如多了一个尾随逗号），`_ensure_critical_config`、Token 回写、微信渠道自愈和 Shell 菜单的写入函数都会把默认值写回磁盘，API Key 和渠道配置随之丢失。现在一律解析失败即中止，原文件不变。
- **部分设备上「创建备份」一直失败**：备份命令缺少 `NODE_ICU_DATA`，接口却仍返回成功。现在补齐环境变量，并以备份文件实际生成为准判断成败。备份列表也能正确显示带时区后缀的文件名时间。
- **菜单输入问题**：在输入框里键入字母 `q` 会取消输入，粘贴内容时搜索框会丢字符，现已修复。
- **预放置环境被误拒**：`setup` 的 Node 版本检查改为以已安装包的 `engines` 为准，Node 22 + `2026.9.1` 的预放置安装不会被新的默认下限拦住。
- **升级后微信渠道崩溃循环**：核心移除 plugin-sdk 子路径后，旧插件的渠道反复退出，升级报告却显示成功。现在按兼容矩阵自动升级插件，默认安装 `2.4.10`。
- **显式回滚会杀死自己**：回滚用 `pgrep -f "openclaw"` 清理进程，BusyBox 上会匹配到回滚脚本本身，服务已停却没有恢复。现在只清理服务用户的进程和 Gateway。
- **`2026.9.36` 上备份失败导致无法升级**：环境变量只绑定到了复合命令的第一条，CLI 带着 root 的 `HOME` 运行，`backup create` 报临时目录不安全。
- **装过 npm 插件的备份恢复不了**：`node_modules/.bin` 的相对软链接被当成路径穿透；新版 `backup verify` 也拒绝旧备份里插件 peerDependency 的绝对链接。现在按解析结果判断，其它越界链接仍然拒绝。
- **恢复备份会删除工作区**：`2026.9.x` 的备份不含 `workspace` 和 `npm`，整目录替换时它们会被一起删除。现在归档里没有的这两个目录会保留。
- **交互式菜单退出后卡住**：打印「再见」后进程不结束，Web 终端停在那里。
- **配置备份无限累积**：`.ipk` 每次安装都在 `/etc/config` 留一份含 Token 的 `openclaw.<时间戳>.bak`，从不清理。现在只保留最近 5 份，其它名称的备份不受影响。
- **配置 AI 模型时终端反复断开重连**：Web 终端把 `script` 输出的原始字节块直接当文本帧发送，中文字符被切到两个块时，浏览器判定 UTF-8 非法并断开，菜单随之重启，正在填写的内容丢失。模型菜单输出多，最容易触发。现在按完整字符转发。
- **BusyBox 上进程清理不生效**：BusyBox 的 `pgrep` 没有 `-u`，部分固件也没有 `pkill`，服务停止、卸载和微信重新登录时都清理不到残留进程，而且不报错。现在改为按 `/proc` 属主查找服务用户的进程，微信登录改用 `pgrep -f`。服务停止时先发 `SIGTERM`，最多等 3 秒再强制结束，避免打断子进程收尾。

### 安全加固

- **API Key 不进命令行参数**：通过环境变量或标准输入交给官方 CLI，不出现在进程列表里。后端输出会过滤掉 Key，上游意外回显时同样隐藏。状态页不显示上游的掩码标签。
- **安装包完整性校验**：已验证版本的 tarball 必须与兼容矩阵记录的 sha512 一致，镜像源返回的文件被篡改或损坏时安装失败。未验证版本的生命周期脚本必须与已验证版本相同。
- **备份恢复不再解压到根目录**：旧版会把归档里 `payload/posix/` 下的所有路径解压到 `/`。现在只解压状态目录子树。上传的归档不能包含状态目录之外的路径、符号链接、硬链接或设备文件。
- **备份文件名白名单**：只允许字母、数字和 `._+-`，所有命令参数统一做 shell 转义。指定的备份不存在时直接报错，不再静默恢复「最新的那一份」。
- **外部插件需确认**：需要官方 Provider 插件时先询问用户，且只允许安装 `@openclaw/*-provider`。
- **Web 终端的 Token 不再写入系统日志**：WebSocket 连接日志原来记录完整 URL，其中含 PTY Token，现在只记录路径。

### 移除

- **「一万AI分享 粉丝专享 API」**：对应的公益站点已停止运营，菜单入口、固定地址和相关模型预设全部删除。已有配置里的 `yiwanai` provider 和 Key 不会被自动删除，需要停用时请切换默认模型，再在菜单 `9` 中删除。
- **`model-presets.json`**：由 `provider-catalog.json` 取代。

### 构建与测试

- **发布流水线的 arm64 musl Node 改为转发 unofficial-builds**：Alpine apk 的 Node 补丁版本经常与目标不一致（查询时 v3.23 与 edge 为 `24.22.1`），原来的精确版本模式会让发布失败。现在下载上游构建，校验 `SHASUMS256.txt`，在 ARM64 容器内运行验证后原样发布。
- **打包清单补全**：`.ipk`、`.run` 和 feeds/SDK 三条路径都安装新增的文件，`test_packaging_parity.sh` 同时覆盖 `.json` 文件。
- **新增测试**：Provider 后端（用替身 CLI 覆盖 Key 传递、认证失败、默认模型保留、自定义 Provider 冲突、模型发现回落、连通性测试）、Provider 目录与两套菜单一致性、旧配置迁移、发布通道选择。`test_openclaw_upgrade_state.sh` 不再调用机器上真实安装的 OpenClaw（新增 `OPENCLAW_CLI=none`）。

### 已知限制

- OAuth 与设备码登录（GitHub Copilot、OpenAI Codex、MiniMax OAuth）只透传官方流程，没有用真实账号验证过。
- 硅基流动中国站的官方文档在核实时无法访问（502），接入参数来自国际站文档与兼容接口约定。
- [#113](https://github.com/10000ge10000/luci-app-openclaw/issues/113) 的整机复位来自固件内核，插件无法修复，只能用预放置安装绕过。新版本组合尚未在这类设备上验证。
- [#110](https://github.com/10000ge10000/luci-app-openclaw/issues/110) 中提到的「配对二维码」建议未包含在本次更新里。
- `2026.10.9` 只在 macOS 上验证过微信插件 `2.4.10` 能加载，没有登录账号。
- 回滚没有在真机上端到端执行。恢复逻辑用真实备份在隔离目录验证过，完整流程只跑过替身环境。升级成功后代码备份会被清理，此时回滚只恢复状态，不恢复旧版核心。

### 社区贡献与致谢

本次更新的问题和方案来自这些反馈，感谢：

- [@KotobaWakusei](https://github.com/KotobaWakusei)：在 [#113](https://github.com/10000ge10000/luci-app-openclaw/issues/113) 提供了 vendor 内核设备上安装触发复位的完整排查数据，以及可行的预放置方案，README 的预放置说明以此为基础。
- [@qwedsazxcce](https://github.com/qwedsazxcce)：在 [#110](https://github.com/10000ge10000/luci-app-openclaw/issues/110) 报告设备配对错误，并确认缺少 `timeout` 是原因。
- [@pbclaodentm](https://github.com/pbclaodentm)：在 [#108](https://github.com/10000ge10000/luci-app-openclaw/issues/108) 持续反馈 Web 控制台和全新部署的问题，并提供了安装日志。
- [@LittleRabbit2023](https://github.com/LittleRabbit2023)：在 [#109](https://github.com/10000ge10000/luci-app-openclaw/issues/109) 报告升级时的 npm 报错。
- [@keyboydg](https://github.com/keyboydg)：在 [#111](https://github.com/10000ge10000/luci-app-openclaw/issues/111) 提出备份下载与上传恢复的需求。

## [2.2.3] - 2026-09-11

本次发布适配 LuCI 深色/暗黑主题，修复状态面板、控制台、高级设置与微信插件页面在深色模式下浅色硬编码导致的背景不可见、对比度不足问题。

### 修复与优化

- **LuCI 深色模式适配 (#107)**：
  - 状态面板（`status.htm`）：面板底色改为透明继承主题，边框与分隔线改用半透明中性色，表格斑马纹与内联代码块在深色/浅色主题下均保持可读；
  - 控制台、高级设置、微信插件页面（`console/advanced/wechat.htm`）：页头标题与说明文字颜色改为继承主题色，移除硬编码浅色（`#333`/`#666`）；
  - 状态面板动态值改用 `textContent` 与 CSS 类写入，移除硬编码内联样式，避免深色主题下内联颜色覆盖页面主题。

## [2.2.2] - 2026-09-11

本次发布修复 v2.2.1 设备配对和控制台访问改动中的残留错误，并收紧升级事务的前端状态判断。

### 修复与安全加固

- **修复设备批准假成功**：非零退出码不再被输出中的 `approved` 字样覆盖；批准后重新查询设备列表并以 `deviceId` 确认结果，无法确认时返回 `unconfirmed`。
- **严格校验设备列表**：统一校验 `pending`、`paired` 和请求 ID 类型，异常 CLI JSON 返回稳定 `error_code`，空列表稳定编码为 `[]`，不再伪装为空列表、触发 Lua 500 或导致前端误报。
- **统一设备 CLI 运行身份**：设备查询和批准使用 `openclaw` 用户、external supervisor 环境及 20 秒超时；CLI 错误输出经截断、ANSI 清理和敏感字段脱敏后返回。
- **修复升级错误轮询**：核心安装、核心升级和插件升级仅在 HTTP 2xx 且后端返回 `status=ok` 后启动轮询；连续三次状态查询失败即停止轮询并提示后台状态待确认。
- **修复控制台 URL 注入与凭据外传**：自定义 HTTPS 地址使用安全数据属性传值，拒绝用户信息段、控制字符、引号及非法端口；外部自定义地址不再自动携带 Gateway Token。
- **明确附件访问路径**：HTTP LAN 页面明确提示 Secure Context 限制，并生成 SSH localhost 隧道命令；“新窗口直达”不再被描述为附件能力修复。
- **增加行为回归测试**：新增设备 JSON/批准语义、控制台 URL 解析及渲染后升级 JavaScript 行为测试。
- **保留升级配置**：IPK 智能合并补齐 `pty_token` 与兼容的 `console_url`，避免覆盖安装后终端令牌意外轮换。

## [2.2.1] - 2026-09-10

本次发布为紧急热修版本，修复基本设置页面渲染崩溃、一键升级无效、设备配对异常处理缺陷，并改善 Web 控制台安全上下文与图片附件支持。

### 修复与优化

- **修复基本设置页面崩溃与升级失效 (#106)**：
  - 修复 `basic.lua` 中未定义 `service_ctl_url` 变量导致页面白屏崩溃的缺陷；
  - 绑定正确的请求端点，确保「一键升级 OpenClaw 核心」能够正常向后台发起升级事务请求。
- **修复设备配对错误处理与假成功语义 (#106)**：
  - 控制器端严格校验 `devices list --json` 及 `devices approve` 的执行退出码与 JSON 解析结果，杜绝网关异常时伪装为 0 待配对成功；
  - 前端界面区分语义：仅当实际批准设备数大于 0 时提示成功并重新载入控制台，无待配对时仅展示信息提示，杜绝死循环重新载入。
- **改善 Web 控制台安全上下文与图片附件支持 (#105)**：
  - 识别现代浏览器安全上下文限制（图片/附件与语音需 HTTPS 或 localhost），新增「访问条件提示（图片/附件与安全上下文）」面板及使用指引；
  - 支持配置反代 HTTPS 控制台地址（`option console_url`），并提供「新窗口直达」入口避免 Mixed Content 限制。
- **契约测试与健壮性加固**：
  - 新增 `test_luci_basic_contract.sh`，在测试流水线中以 Lua 解释器真实执行 CBI 模型渲染，杜绝变量缺失；
  - 强化设备配对测试与控制台接入测试断言。

## [2.2.0] - 2026-09-06

本次发布全面适配 OpenClaw 2026.9.1 最新稳定版基线，完成安全升级事务、外部 Supervisor 治理、微信插件 2.4.8 与废弃特性清理。

### 新增与优化

- **OpenClaw 2026.9.1 基线适配**：默认 OpenClaw 升级至 `2026.9.1`，Node.js 运行时基线升级至 `22.23.2`，微信插件升级至 `@tencent-weixin/openclaw-weixin@2.4.8`（兼容 openclaw >=2026.5.12）。
- **安全升级事务机（Staging & Explicit Rollback）**：
  - 杜绝原地破坏性 npm 覆写，升级采用独立 Staging 暂存目录提取与包契约校验（`openclaw-package-contract.js`），支持 npm lifecycle 白名单过滤。
  - 新增 `openclaw-upgrade-state.sh`，在 `.luci-openclaw-upgrade/status.json` 中完整记录升级事务状态（`phase`、`target_version`、`backup_verified`、`migration_started`、`rollback_mode`、`error_code`）。
  - 确立安全红线：迁移一旦开始，任何失败均进入 `recovery` 状态并保留 2026.9.1 候选与迁移状态，严禁旧代码自动覆写已迁移数据库，必须通过 `rollback-explicit` 进行受控的显式回滚。
- **外部 Supervisor 治理**：
  - 在 procd 守护进程、LuCI 运行时以及 CLI 执行环境中全面注入 `OPENCLAW_SUPERVISOR_MODE="external"` 与 `OPENCLAW_SERVICE_REPAIR_POLICY="external"`，禁止上游内部 supervisor 干预 OpenWrt procd 的进程与自愈生命周期。
- **废弃补丁与弃用配置清理**：
  - 彻底移除对旧版本 upstream dist 的历史猴子补丁（`patch_iframe_headers`、`patch_webchat_session_conflict`）。
  - 彻底移除上游已废弃的配置项 `gateway.controlUi.dangerouslyDisableDeviceAuth` 及 `d.plugins.installs` 写入，全量契约测试均已锁定。
- **微信插件运行时合约验证**：
  - 微信插件升级至 `2.4.8`，废弃脆弱的纯文本正则匹配，改用官方 JSON 合约 `plugins inspect openclaw-weixin --runtime --json` 与 `plugins registry --refresh --json` 验证渠道健康度。
- **前端体验与低负载轮询优化**：
  - LuCI 状态页面轮询增加 `document.hidden` 检查与 `visibilitychange` 事件监听，后台标签页自动挂起轮询，切换回前台时即时触发刷新，降低 OpenWrt 路由器 CPU 负载。
  - 安装弹窗明确标注 `v2026.9.1 (已验证版)` 与 `最新版 (未经验证)`，并在 openclaw-env 未就绪时优雅兜底。
- **Web 控制台原生会话内嵌与自动探活**：
  - Web 控制台页面原生内嵌 OpenClaw 官方 WebChat / Control UI 会话 iframe，携带 Gateway 鉴权令牌自动免密登录，支持一键全屏切换与会话就地刷新；
  - 增加状态探活轮询机制，网关启动中时自动平滑重试并完成内嵌载入，无需手动 F5 刷新；增加 HTTPS 混杂内容安全指引。
- **一键设备配对管理（Web 端与终端配置）**：
  - 全面支持 OpenClaw 2026.9.1 新增的设备配对安全机制，在 Web 控制台与终端配置页增加待配对请求悬浮检测卡片与一键批准功能；
  - 交互式终端与 Shell 菜单新增 `[p] 设备配对管理 / 一键批准设备配对`，支持批量或单独批准，免除手动复制复杂 ID 的门槛；
  - 在 Web 界面与终端各处醒目标注安全风险提示，且控制器使用 `post()` + CSRF 保护，对客户端元数据做 HTML 转义杜绝存储型 XSS。
- **配置管理模型菜单优化与终端重连加固**：
  - 移除模型提供商顶级菜单中硬编码的具体过时模型名称，具体型号选择移交二级向导动态发现与精选预设；
  - 修复终端配置点击重启后因连接代际竞争导致的“等待服务就绪... 5秒后重试”无限循环问题，引入序列锁与 Cookie 凭据注入，实现秒级就地重连。

## [2.1.1] - 2026-08-27

本次维护以 OpenClaw 2026.7.1-2 为基准，逐项核对配置写入与上游 schema 的一致性。
当前适配版本已等于 npm `latest`，因此**未升级 OpenClaw 版本**，修的是项目自身
与现行 schema 的既有偏离。

> 版本号说明：`v2.1.0` 标签（2026-07-27）出自 `release/v2.1.0-openclaw-2026.6.33`
> 分支，适配的是更旧的 OpenClaw 2026.6.33，与 main 的 2.0.12 语义倒挂。
> 为避免版本号回退，本次直接发布 2.1.1 并明确适配 2026.7.1-2。

### 修复配置丢失（严重）

- **配置管理界面写入可能清空整份配置**：`readConfig()` 在 `JSON.parse` 失败时返回 `{}`，
  调用方随后 `writeConfig()` 把空对象写回磁盘。实测一份仅多出尾随逗号的配置
  （OpenClaw 自身的 JSON5 解析器可容忍），用户只改一个网关端口，文件即从 124 字节
  （含 apiKey）变成 40 字节，`models.providers` 与 API Key 全部丢失。
  现改为解析失败即中止写入，并给出 `doctor --fix` / `config validate` / `last-good` 恢复指引。
- **服务启动时同样会清空配置**：`init.d` 的 `sync_uci_to_json()` 有同类缺陷，且位于
  `start_service` 路径上自动执行，不需要用户操作。实测一次普通的
  `/etc/init.d/openclaw start` 就会让 apiKey 与 `channels.openclaw-weixin` 消失。
  现改为解析失败即跳过同步，配置原样保留。
- 配置写入改为原子操作：写前备份（`.luci-pre-write`，不占用 OpenClaw 自己的 `.bak` 轮转链）
  → 临时文件 → 回读校验 → `rename` 替换，并保留原文件权限位。

### 修复配置类型与键名（严重）

- **所有配置值都被写成字符串**：`json_set` 原实现"读取值并作为字符串保存"，
  而上游严格校验类型，实测拒绝 `gateway.port: Invalid input`、
  `acp.dispatch.enabled: Invalid input (allowed: true, false)`、
  `channels.telegram.enabled: must be boolean`。现按 schema 类型表自动判定
  number/boolean/string/json。注意 `init.d` 只在冷启动修正这些字段，而
  `restart_gateway` 走 SIGUSR1 快速重载不经过修正——这正是"改完配置重启后网关起不来"的路径。
- **日志级别设置从未生效**：`gateway.logLevel` 不在 schema 中
  （`gateway.additionalProperties: false`），`config set` 直接报 `Unrecognized key`，
  手写进文件则被静默忽略。改为正确键 `logging.level`，菜单补齐上游 7 档枚举
  （silent/fatal/error/warn/info/debug/trace），并清理旧配置里的错误键。
- **绑定地址提供了上游不接受的值**：`gateway.bind=all` 实测被拒
  （允许 auto/lan/loopback/custom/tailnet）。菜单改用上游枚举，旧值 `all`
  自动映射为 `custom` + `customBindHost=0.0.0.0`。
- 修复一类"假成功"：写入失败时界面仍打印 ✅。`--set` 与端口/模式/ACP/绑定地址
  菜单现在都检查返回码；端口另加 1–65535 校验；仅在 JSON 写入成功后才同步 UCI。

### 修复功能不可达

- **备份与重置菜单有三个选项打不开**：菜单打印 1–5，`case` 分支却只有
  `1) 2) 3) c) d)`，导致「查看备份列表」「从最新备份恢复」「完全恢复出厂」
  按提示操作只会得到"无效选择"，真正的逻辑挂在从不显示的 `c`/`d` 上。已修正键位。

### 修复 Telegram 配对（issue #98）

- 「Telegram 配对助手」调用的 `openclaw models auth login-telegram-bot` 在 2026.6+
  已移除，实测报 `Too many arguments for this command`。改为对齐上游
  `openclaw pairing list` / `pairing approve`，与 shell 侧早已正确实现的流程一致。
  配对与 Bot Token 配置是两件不同的事，本次明确区分，不合并为同一入口。

### 修复打包与 feeds 集成（issue #60）

- OpenWrt 25.x 下 `Ignoring feed 'openclaw' - index missing`：不再依赖 `luci.mk`
  的隐式 Package 生成，统一 `include package.mk` 并显式定义 `Package/...`。
- Makefile 漏装交互式菜单：`oc-config-interactive.js` 与 `oc-menu-engine.js` 只在
  build 脚本里被 `cp *.js` 带上，走 feeds/SDK 编译的包会缺这两个文件，此时
  `can_use_interactive()` 静默回落到功能较少的传统菜单——用户看不到报错，
  只会觉得界面与教程不一致。现三条打包路径清单一致。
- 保留 `libstdcpp6` 依赖（issue #28：缺失会导致 Node.js 无法运行）。

### AI Provider / Model 清单改造

- **不再硬编码易过期的模型 ID**。用 OpenClaw 2026.7.1-2 实测核对，原菜单里
  `openai/gpt-5.2`、`gpt-5-mini`、`gpt-4.1`、`o3`、`o4-mini`、
  `claude-sonnet-4-20250514`、`claude-opus-4-20250514`、`claude-sonnet-4.5`、
  `xai/grok-4`、`grok-3`、`deepseek/deepseek-r1`、`meta-llama/llama-4-maverick`、
  `01-ai/Yi-1.5-34B-Chat-16K`、`Qwen/Qwen2.5-*`、`THUDM/glm-4-9b-chat`、
  `github-copilot/gpt-4.1`、`gpt-4o` 等在上游 catalog 中均已不存在。
- 改为三层架构：精选预设 `model-presets.json`（shell 与 JS 共读的唯一数据源，
  14 provider / 44 模型，32 条 builtin 预设已逐条核对存在）→ 动态发现
  `openclaw models list --provider <id>`（带 6s 超时，失败静默回落）→ 手动输入
  （永久保留的兼容出口）。上游模型迭代时不必再改本插件。
- SiliconFlow 非 OpenClaw 内置/官方插件 provider，无法用上游 catalog 核实模型 ID，
  改为引导用户从官方模型广场复制当前 ID——与其留一份会腐坏的列表，不如给可靠来源。

### 安全

- **状态变更端点缺少 CSRF 保护**：`service_ctl`（启停服务）、`uninstall`（删除运行环境）、
  `plugin_upgrade`（下载执行 .run）、`backup`（create/restore/delete）、
  `get_token`（返回网关与 PTY 凭据）原为 `call()`，允许 GET 触发且不校验 token，
  诱导已登录管理员访问一个链接即可卸载环境或读出凭据。现改为 `post()`，
  前端 8 处调用同步改为带 CSRF token 的 POST。只读端点保持 `call()` 不变。
- **Web PTY 头部过度开放**：移除 `Access-Control-Allow-Origin: *` 与
  `X-Frame-Options: ALLOWALL`，CSP 从 `default-src *` 收紧到 `'self'`
  （保留 `unsafe-inline`——页面确有内联块；去掉 `unsafe-eval`），
  新增 `Referrer-Policy: no-referrer`。WebSocket token 校验未削弱。
- **PTY token 泄漏**：页面原先把含 token 的 WebSocket URL 写进可见调试文本与 console。
  现读取后立即用 `history.replaceState` 从地址栏移除，展示与日志一律用脱敏 URL。
- **恢复 profile 隔离能力**：`openclaw-env` 生成的 CLI wrapper 无条件 export
  `OPENCLAW_HOME` 等变量，把官方文档承诺的 per-instance 环境变量与
  `openclaw --profile` 全部覆盖，导致无法按官方文档跑多实例网关、
  也无法做隔离的配置写入测试。改为仅在调用方未提供时填默认值。

### 测试

- 新增测试 runner `tests/run_all.sh`，测试数从 7 项增至 16 项，全部通过。
- 新增契约测试：配置写入安全、配置类型、菜单按键覆盖、打包清单一致性
  （含真实构建 `.ipk` 并解包校验）、模型预设架构、Telegram 配对语义、
  init.d 启动同步安全、LuCI CSRF、Web PTY 安全。
- 上游 schema 关键字段类型固化为 `tests/fixtures/openclaw-schema-types.tsv`。
- 每项契约测试均用变异测试反向验证过：故意退化实现后测试必须失败，
  确保护栏不是"永远通过"的空壳。

---

## [2.0.12] - 2026-08-22

### 适配 OpenClaw v2026.7.1-2

- `OC_TESTED_VERSION` 更新为 `2026.7.1-2`（npm `latest` 稳定标签），稳定版安装走该版本号。
- Node.js 最低要求从 `22.19.0` 提升到 `22.22.3`，对齐 OpenClaw 2026.7.x 的 `engines.node`；默认 Node 仍为 `22.23.0`（musl LTS），无需重新下载。
- 微信插件维持 `@tencent-weixin/openclaw-weixin@2.4.6`（上游最新稳定版）。
- 适配 2026.7.x 插件目录所有权安全检查：`doctor --fix`（init.d 版本迁移）与配置终端的 `doctor` 诊断改为以 `openclaw` 服务用户执行，避免 root 上下文把 openclaw 属主的微信插件判为 suspicious ownership 后自动清理 `plugins.allow` / `channels` 配置。
- doctor 版本标记提取正则保留补丁后缀（`2026.7.1-2`），避免上游补丁版迭代时跳过配置迁移。
- 修复 CI 中 `OC_TESTED_VERSION` 提取正则无法匹配带连字符版本号（如 `2026.7.1-2`）的问题。

### 修复

- 修复微信插件安装/登录最后一步必然失败的问题：启用插件的内置 JS 使用了 `path.dirname` 却未 `require('path')`，导致 `ReferenceError`（对应 #88、#96）。
- 修复 LuCI 停止/重启网关时优雅停止命令失效的问题：裸 `openclaw gateway stop` 在 uhttpd 环境 PATH 不可达，改为调用安装目录 CLI wrapper 全路径（对应 #100）。
- LuCI 侧安全根目录白名单回退实现与 `paths.lua` 对齐（补 `/openclaw`、`/srv/*/openclaw`、`/overlay/upper/opt/openclaw`）。
- `/etc/config/openclaw` 补充 `pty_token` 字段声明，配置结构自文档化。

### 优化

- Node.js 下载增加 SHA256 完整性校验：官方 / unofficial-builds / npmmirror 镜像拉取同目录 `SHASUMS256.txt` 比对；自托管 `node-bins` 资产优先校验 `.sha256` 边车文件，旧资产无哈希时降级为体积检查并告警。
- CI 构建流程新增契约测试步骤（`tests/` 全部 shell + lua 测试），版本断言不同步将直接阻断发布。
- README 修正：移除目录结构中不存在的 `download_deps.sh`；Release 产物说明与 CI 实际行为对齐。

---

## [2.0.11] - 2026-07-10

### 修复微信扫码后 Gateway 丢失插件

- 微信安装、升级和登录前置检查改为使用官方 `plugins enable openclaw-weixin`、`plugins registry --refresh` 和 `plugins inspect` 完成闭环。
- 只有官方 npm 安装记录、SQLite 注册表和微信 channel capability 全部验证通过后，LuCI 才返回安装成功。
- 启动自愈不再删除 OpenClaw 官方生成的 `plugins.entries.openclaw-weixin`，并在 Gateway 启动前以 `openclaw` 用户刷新和验证注册表。
- 修复扫码认证已保存，但 Gateway 重启后只加载 `memory-core` 并报 `invalid channels.start channel` 的问题。

### 验证

- 增加插件启用、SQLite 注册表刷新、加载能力校验和冷启动自愈的契约断言。

---

## [2.0.10] - 2026-07-08

### 修复微信渠道配对

- 适配 OpenClaw 2026.6.11 SQLite `installed_plugin_index`，微信安装与升级改用官方 `openclaw plugins install --pin` 写入插件索引。
- 启动时检测旧 npm 直装目录并一次性迁移到官方插件索引，同时补齐 `plugins.allow` 和 `channels.openclaw-weixin.enabled`。
- 微信安装、升级和登录流程增加 `https://ilinkai.weixin.qq.com` 连通性检查，日志直接显示 HTTP、TLS 或 timeout 结果。
- 兼容没有 `su` / `runuser` 的 OpenWrt 固件，微信安装、升级、登录和下线改用 `start-stop-daemon` 兜底以 `openclaw` 用户执行。
- 微信安装网络探测优先使用 `curl`，避免低内存/精简 musl 固件上 Node `fetch` 触发 undici Wasm OOM。
- 不再只用 npm 直装并写入已废弃的 `plugins.installs`，避免扫码成功后配置保存导致插件注册丢失。
- 微信插件安装/升级不再预先停止 Gateway，避免反复安装触发 procd crash-loop。
- LuCI 状态页和 `status_service` 增强 procd 状态识别，能区分真实启动中、stale pidfile 和 crash-loop 抑制，不再误显示“正在启动”。
- 微信登录前补充 Node、python3、插件目录、账号状态目录和配置写权限检查，并清理残留登录进程与旧二维码状态。
- 登录失败时在 LuCI 页面展示真实日志详情，不再只显示“登录失败”。
- 二维码链接提取更稳，页面明确提示“点击链接后用微信扫码”。
- README 补充微信插件正确配对流程和常见失败原因。

### 修复权限混乱

- 新增统一权限修复工具 `openclaw-permissions.sh`。
- 避免把整个 `OC_DATA` 或 `OC_STATE_DIR` 递归改成 `openclaw`。
- `npm/projects` 及插件源码保持 `openclaw` 可写，匹配官方 managed npm generation 生命周期。
- retained npm generation 目录保持可清理，修复 Gateway 清理旧 generation 时的 `EACCES`。
- legacy `extensions` / `archived-extensions` 保持 root-owned，降低 OpenClaw 插件安全检查误报风险。

### 更新一万AI分享粉丝专享 API

- `gpt-5.5` 默认上下文声明调整为 1,000,000 tokens，单次请求的实际可用上限仍以上游 API 为准。

### 修复检测升级

- “快捷操作 → 检测升级”改为语义版本比较，只在远端版本真正高于当前版本时提示升级。
- 本地版本高于 GitHub latest 时不再误判为可升级。
- 已实测旧版 `2.0.8` 可通过 LuCI 检测并一键升级到 `2.0.9`，升级日志返回成功且服务保持正常。

### 修复干净安装启动失败

- 修复首次安装后 `doctor --fix` 可能移除 `gateway.auth.token`，导致 Gateway 绑定 LAN 时因缺少认证直接退出，页面显示“启动失败，退出码 78”。
- `doctor --fix` 执行环境补齐 `NODE_ICU_DATA` 和 Node/OpenClaw PATH，避免部分 musl 固件上配置迁移阶段触发 ICU/Unicode 正则错误。
- Gateway 启动时增加 `OPENCLAW_GATEWAY_TOKEN` 环境变量兜底，确保 JSON 配置被迁移工具改写后仍能使用 UCI token 启动。
- `.run` 安装器补齐运行依赖安装，避免精简固件缺少 GNU tar 时 Node.js `.tar.xz` 解压失败。
- `openclaw-env setup` 改为先完整解压验证 Node.js，再替换正式目录；安装失败时保留已有运行目录，避免重装失败清空 `/opt/openclaw`。

### 修复 Web 控制台连续对话

- 启动 Gateway 前自动修补 OpenClaw 2026.6.11 的 WebChat 会话初始化冲突，避免 Web 控制台第一条能回答、第二条报 `reply session initialization conflicted`。
- WebChat 会话不再因上一轮 assistant transcript 写入时间被误判为需要 rollover。
- 当同一 sessionId 的 WebChat 写入在用户消息追加后发生 revision 变化时，自动合并当前 session entry 后继续提交。

### 验证

- 通过 shell / Node / Lua 语法检查。
- 通过契约测试 `tests/test_openclaw_contracts.sh`。

---

## [2.0.9] - 2026-07-04

### 修复微信 npm 插件注册

- 微信插件安装和升级成功后，自动把 npm 安装目录注册到 OpenClaw 配置的 `plugins.installs.openclaw-weixin`。
- 同步确保 `plugins.allow` 包含 `openclaw-weixin`，并启用 `channels.openclaw-weixin.enabled`，避免登录时再次提示安装插件。

### 测试

- 增加微信 npm 插件安装后配置注册的契约断言。

---

## [2.0.8] - 2026-07-04

### 修复 ARM64 Node.js 下载资产不一致

- 默认 Node.js 更新为 `22.23.0`，与 GitHub Release 和长期 `node-bins` 中的 ARM64 musl 资产保持一致。
- 同步更新 `build-node-musl.yml` 手动构建参数，避免后续手动构建继续产出旧版本 Node.js。
- `node-bins` release 已补齐 `node-v22.23.0-linux-arm64-musl.tar.xz`，用于 ARM64 OpenWrt/iStoreOS 在线安装。

### 测试

- 更新 Node.js 默认版本、Node 版本比较和 ARM64 musl 打包契约测试。

---

## [2.0.7] - 2026-07-04

### 适配 OpenClaw v2026.6.11

- `OC_TESTED_VERSION` 更新为 `2026.6.11`，继续默认安装 npm `latest` 稳定标签。
- 保持默认 Node.js `22.22.2` 和最低要求 `22.19.0`，满足 OpenClaw `2026.6.11` 的 `engines.node`。
- README 同步当前适配版本：OpenClaw `2026.6.11`、微信插件 `@tencent-weixin/openclaw-weixin@2.4.6`、微信 CLI `2.1.4`。

### 修复微信插件安装、登录和卸载

- 微信插件安装和升级时，如缺少 `python3`，后台自动尝试 `opkg update && opkg install python3-light`，失败后在安装日志给出手动命令。
- 微信登录前只修复 npm cache、tmp、微信账号状态目录和配置文件权限，避免递归改写插件代码目录属主。
- 微信登录增加 `openclaw` 用户写权限预检，目录不可写时直接在二维码日志返回明确错误。
- 微信卸载会清理 legacy extensions、npm projects 中的微信插件包、微信账号状态目录，并用 Node.js 结构化删除 `plugins.allow`、`plugins.installs`、`plugins.entries`、`channels`、`channel` 中的 `openclaw-weixin/weixin` 配置。
- 备份 API 改用统一安装路径 helper，兼容用户把 `install_path` 误填成 `/mnt/data/openclaw` 的场景。

### 测试

- 更新 OpenClaw 默认版本契约到 `2026.6.11`。
- 增加微信插件自动安装 `python3-light`、登录权限预检和卸载清理 npm projects/config 的契约断言。

### 致谢

感谢以下用户通过 Issue 或 PR 提供问题反馈、复现信息和修复思路：

- @hotwa (#85)
- @djbadboyvip (#94)、@alan9771 (#93, #82)、@luckymai3688 (#92, #91)、@lucian521 (#90)
- @svgr110 (#89)、@Cuscito (#88)、@hwliu11 (#84)、@sam528300-lab (#78)
- @yiyibuguai (#75)、@xuguoliang189 (#64)、@ampcwin (#70)、@okareyouok (#60)

---

## [2.0.6] - 2026-06-08

### 适配 OpenClaw v2026.6.1

- `OC_TESTED_VERSION` 更新为 `2026.6.1`，默认稳定版跟随 npm `latest` 稳定标签。
- 默认 Node.js 运行时更新为 Alpine musl LTS `22.22.2`，最低要求同步提升到 `22.19.0`，匹配 OpenClaw 2026.6.x 的 `engines.node`。
- 安装脚本不再从当前 Node 版本静默回退到旧版 V1 tarball，避免下载失败后装入过低 Node.js 并在 OpenClaw 安装后失败。
- ARM64 musl 预编译 Node.js 构建流程改用 Alpine 原生 LTS 包，避免 glibc 二进制转换为 musl 后运行失败，并校验默认路径和自定义安装路径均可运行。

### 修复安装、控制台与状态体验

- Node.js 下载失败时保留明确失败路径，避免 ARM64 musl 缺少当前版本资产时误判为可继续安装。
- Web 控制台改为新窗口打开，继续强制使用 HTTP Gateway URL 和最新 token，规避 LuCI HTTPS、iframe 安全头和旧 token 混用问题。
- 状态接口和页面继续区分“运行中 / 启动中 / 启动失败”，并保留 procd Gateway 退出码，便于定位升级后的启动失败。
- 保留微信插件安装预检和权限修复链路，覆盖 `python3`、`openclaw` 用户、npm cache、tmp 和数据目录权限。

### 测试

- 更新 OpenClaw/Node.js 版本契约测试。
- 新增控制台新窗口、状态失败展示、ARM64 musl Node 打包与路径兼容契约测试。

### 致谢

感谢以下用户通过 Issue 或 PR 提供问题反馈、复现信息和修复思路：

- @djbadboyvip (#94)、@alan9771 (#93, #82)、@luckymai3688 (#92, #91)、@lucian521 (#90)
- @svgr110 (#89)、@Cuscito (#88)、@ayysama (#87)、@jameslau-tech (#86)、@hwliu11 (#84)
- @zhuxf8 (#81)、@yiyibuguai (#80)、@nbagui (#79)、@sam528300-lab (#78)、@hotwa (#85)

---

## [2.0.5] - 2026-05-15

### 适配 OpenClaw v2026.5.12

- `OC_TESTED_VERSION` 更新为 `2026.5.12`，默认稳定版固定到 npm `latest` 稳定标签。
- 保持 Node.js 默认运行时 `22.16.0`，安装后按 OpenClaw `engines.node` 最低要求执行强校验；版本过低会直接失败并输出明确日志。
- 文档补充 `2026.5.14-beta.2` 不作为默认稳定版的说明。

### 修复权限与路径问题

- 保留公开 UCI 字段 `openclaw.main.install_path`，新增统一路径规范化逻辑。
- 兼容用户误填 `/mnt/data/openclaw`，避免实际路径变成 `/mnt/data/openclaw/openclaw`。
- 拒绝相对路径、空白字符、shell 特殊字符和 `/tmp`、`/usr`、`/overlay` 等危险根目录。
- `profile.d/openclaw.sh` 不再全局 `export HOME="$OC_DATA"`，仅在 `openclaw` 命令包装器内注入 HOME，避免影响 SSH/zsh/oh-my-zsh。
- 卸载逻辑移除 `chmod -R 777`，并将 `rm -rf` 限定到规范化后的 OpenClaw 运行根目录。
- 安装前新增写入探针，提前识别 overlay 已满、只读挂载或目标挂载点不可写。

### 修复微信插件链路

- 微信插件安装和升级前检查 `python3`、`openclaw` 系统用户、npm cache/tmp/data 写权限。
- 统一以 `openclaw` 用户运行微信插件 CLI，并显式传入 `OPENCLAW_CONFIG_PATH`、`NPM_CONFIG_CACHE`、`TMPDIR`。
- 自动迁移旧渠道名 `weixin` 到 `openclaw-weixin`。
- 保留 Web PTY `cmd=wechat` 初始化能力，微信向导入口不被破坏。

### 修复 LuCI 与打包

- 状态页区分“启动中”和“启动失败”，并显示 procd gateway 退出码。
- Web 控制台每次加载前重新读取 token，强制使用正确的 HTTP Gateway URL，避免旧 token 或 HTTPS 混用。
- `Makefile`、`.run`、`.ipk` 打包清单补齐 `wechat.htm`、rpcd ACL、共享 shell/Lua helper。
- 主包不再直接生成 `openclaw.zh-cn.lmo`，避免与 `luci-i18n-openclaw-zh-cn` 文件冲突。

### 测试

- 新增路径规范化、卸载保护、profile HOME、Node 版本比较、打包清单、微信安装预检和控制台 token URL 的契约测试入口。

### 致谢

感谢以下用户通过 Issue 或 PR 提供问题反馈、复现信息和修复思路：

- @svgr110 (#89)、@Cuscito (#88)、@ayysama (#87)、@Jameslau-tech (#86, #66)
- @hotwa (#85, #83, #63)、@hwliu11 (#84)、@alan9771 (#82, #65)、@zhuxf8 (#81)
- @yiyibuguai (#80, #75)、@nbagui (#79)、@sam528300-lab (#78)、@392377870 (#77)
- @ouyangmland (#76, #68, #67)、@lucian521 (#74)、@jiangxiaoqiang-cloud (#73)、@LuckyMai (#72, #62)
- @xuguoliang189 (#71, #64)、@ampcwin (#70)、@natserver (#69)、@jh620026 (#61)、@okareyouok (#60)

---

## [2.0.4] - 2026-04-10

### 适配 OpenClaw v2026.4.9

本次更新适配 OpenClaw 最新稳定版本 (2026.4.9)，包含多项破坏性配置变更处理和安全策略适配。

#### 版本变更
- **OC_TESTED_VERSION**: 从 2026.3.28 更新到 2026.4.9 (跨 12 个版本)
- **Node.js 版本**: 保持 22.16.0 (v2026.4.x 最低要求 >= 22.14.0)

#### 更新日志 UI 深度优化

参照 GitHub Releases 和 App Store 更新页面的设计规范，重构「检测升级」按钮触发的更新日志显示区域：

- **Markdown 渲染引擎重构** (`ocMarkdownToHtml` 函数):
  - 中英文混排字体栈优化：`PingFang SC` / `Microsoft YaHei` / `Noto Sans SC` + 系统字体回退
  - 字体渲染增强：`text-rendering: optimizeLegibility` + 抗锯齿平滑
  - 标题层级比例重构：一级标题 (20px) → 二级 (17px) → 三级 (15px) → 四级 (14px)
  - 代码块样式：圆角边框 + 等宽字体栈 (`SF Mono`, Consolas, Menlo)
  - 链接悬停效果：底部边框渐显动画
  - 列表标记美化：统一的 `list-style-position: inside` + 行高优化 (1.75)

- **版本状态徽章设计**:
  - 「有新版本」状态：渐变金色背景 + 橙色边框
  - 「已是最新」状态：渐变绿色背景 + 绿色边框
  - 「无法检查」状态：灰色背景 + 中性边框
  - 版本号使用等宽字体徽章样式，增强可读性

- **更新日志容器设计**:
  - 卡片式布局：圆角 + 微阴影 + 白色背景
  - 版本标题栏：渐变背景 + 蓝色版本徽章 + GitHub 跳转链接
  - 内容区滚动条美化：`scrollbar-width: thin` + 自定义颜色
  - 操作按钮区：分组设计 + 阴影增强

- **视觉细节优化**:
  - 段落间距：12px 统一间距
  - 行高优化：中文场景 1.75-1.8
  - 字间距微调：标题 `-0.02em`，正文 `0.01em`
  - 颜色层级：主标题 `#1f2328` → 正文 `#32383f` → 次要文本 `#656d76`

#### 破坏性变更处理 (v2026.4.5)

OpenClaw v2026.4.5 移除了多项旧版配置别名，本版本新增自动清理逻辑：

- **已废弃配置清理**: `sync_uci_to_json()` 新增清理以下废弃字段
  - `talk.voiceId` / `talk.apiKey` — 语音功能配置迁移
  - `browser.ssrfPolicy.allowPrivateNetwork` — SSRF 策略重构
  - `hooks.internal.handlers` — 内部钩子迁移
  - `channel.*.allow` / `group.*.allow` / `room.*.allow` — 迁移到 `enabled` 字段
  - `agents.defaults.cliBackends` — CLI 后端配置废弃

- **配置迁移工具集成**: 服务启动时自动调用 `openclaw doctor --fix` 迁移遗留配置

#### 权限模型适配 (v2026.4.7/4.9)

OpenClaw 新增了严格的环境变量安全检查，阻止危险环境变量覆盖：

- **环境变量安全审计**: `start_service()` 注入环境变量前进行路径安全验证
  - 阻止包含特殊字符 (`$`, `` ` ``, `|`, `&`) 的路径
  - 阻止 `/proc/*`, `/sys/*`, `/dev/*` 等危险目录
  - 确保 `JAVA_HOME`, `RUST_*`, `GIT_*`, `KUBECONFIG`, `AWS_*` 等危险变量不被意外注入

- **命令授权策略更新**: 适配 v2026.4.7 的权限收紧
  - `/allowlist add/remove` 现需要所有者授权 (LuCI 会话验证已满足)
  - `gateway config.apply` 阻止修改 exec 审批路径

#### 安全更新

- **依赖安全**: `basic-ftp` 强制升级到 5.2.1 (修复 CRLF 命令注入漏洞 CVE)
- **浏览器 SSRF**: 新增安全策略配置选项 (默认不启用内网访问白名单)

#### 改进

- **配置验证增强**: 服务启动时先执行配置 schema 验证，失败时自动尝试修复
- **iframe 安全头修补**: 适配 v2026.4.x 新的安全头位置
  - v2026.4.x 将 `X-Frame-Options` 和 `frame-ancestors` 设置从 `gateway-cli-*.js` 迁移到 `server.impl-*.js`
  - `patch_iframe_headers()` 函数现已支持两个位置的安全头修补
  - 解决 Web 控制台 iframe 嵌入被阻止的问题
- **错误提示优化**: 配置迁移失败时输出详细的诊断信息
- **移除 Gemini CLI 安装**: OpenClaw v2026.4.x 已废弃 `google-gemini-cli-auth` 插件
  - 节省约 155MB 磁盘空间
  - 减少安装时间约 30~60 秒
  - 用户配置 Google Gemini 请使用 API Key 方式 (推荐)
- **修复微信插件加载失败**: 清理 jiti 缓存目录解决权限冲突
  - jiti 编译 TypeScript 时在 `/tmp/jiti` 创建缓存
  - 服务启动前自动清理，避免 openclaw 用户无法写入

#### 修复 (2026-04-10)

- **权限修复 EACCES 错误**: `doctor --fix` 以 root 运行后创建的文件导致 Gateway 无法写入
  - 根因: `doctor --fix` 在服务启动时以 root 身份执行，可能创建 root 所有的配置文件
  - 症状: `EACCES: permission denied, open '.../agents/main/agent/models.json.xxx.tmp'`
  - 修复: `init.d/openclaw` 在 `doctor --fix` 后自动修复非 extensions 目录权限
  - 同时修复 `openclaw-env factory-reset` 后的权限问题

- **OpenWrt 兼容性**: 无 `ss` 命令时 Gateway 重启检测失败
  - 根因: `oc-config-interactive.js` 直接调用 `ss` 命令，部分精简固件未安装
  - 修复: 优先使用 `ss`，不存在时回退到 `netstat`

- **新增交互式菜单引擎**: `oc-menu-engine.js`
  - 方向键导航、搜索过滤、粘贴支持 (Bracketed Paste Mode)
  - 纯 Node.js 实现，零外部依赖
  - 用于 SSH 命令行配置体验优化

#### 技术细节

**新增函数**:
- `_validate_path()`: 环境变量路径安全验证
- `_run_config_migration()`: 执行 OpenClaw 官方配置迁移工具

**修改文件**:
- `root/etc/init.d/openclaw`: 配置同步逻辑、环境变量注入、权限修复
- `root/usr/bin/openclaw-env`: OC_TESTED_VERSION 版本号、factory-reset 权限修复
- `root/usr/share/openclaw/oc-config-interactive.js`: ss/netstat 兼容性
- `root/usr/share/openclaw/oc-menu-engine.js`: 新增交互式菜单引擎

---

## [2.0.3] - 2026-04-03

### 修复

- **微信插件安装失败 (exit: 127)**: 当 Gateway 未运行或路径检测失败时，`npx` 命令指向不存在的路径导致安装失败
  - 根因: `get_actual_install_path()` 依赖 Gateway 进程运行时返回正确路径，Gateway 未启动时返回默认值 `/opt/openclaw`，但实际安装路径可能是 `/mnt/data/openclaw` 等自定义路径
  - 修复: `action_wechat_install()` 和 `action_wechat_upgrade_plugin()` 新增多层路径校验逻辑：
    1. 先检查默认检测到的 `npx` 是否存在
    2. 不存在时回退到 UCI 配置的 `install_path`
    3. 最后遍历常见备用路径 (`/mnt/data/openclaw`, `/opt/openclaw`, `/overlay/upper/opt/openclaw`)
    4. 所有路径都无效时返回明确的错误提示，而非模糊的 exit 127

---

## [2.0.2] - 2026-03-31

### 新增功能

#### 适配微信通道插件 (openclaw-weixin)

- **多账号操作面板**: 新增完善的多账号登录登出功能机制，重构 Lua API (`login_cmd`/`logout_cmd`/`install_cmd`/`upgrade_cmd`) 使其支持精细化的多实例运行调度。
- **登录交互优化**: 解决由于未完成登录流程导致的环境锁定问题，后台新增自愈能力 (`pkill -f 'channels login.*openclaw-weixin'`)。
- **安全沙箱无缝衔接**: 修复了 Web 触发命令时的 `blocked plugin candidate: suspicious ownership` 安全警告，完整平滑降权至 `openclaw` 用户组执行。

**💡 微信通道使用细节提醒：**
1. **多开隔离**：所有上号的微信机器人互不干扰，尽管在 Web 控制台大盘上聊天日志看起来像在一起，但由于后端存在独立的 `BotID / AccountID / Session` 多元结构体鉴权区分，他们在底层是**绝对隔离**的记忆！
2. **退出登录**：遇到登录卡死或想强制下线，点击界面对应微信号的“退出登录”即可强制切除对应后端通道进程。

#### 支持自定义安装路径

- **功能描述**: 用户现在可以将 OpenClaw 运行环境安装到自定义路径（如第二块硬盘 `/mnt/data`）
- **LuCI 界面**: 安装对话框增加自定义路径输入框，支持实时检测目标路径的可用空间
- **系统检测**: 安装前系统配置检测会检测自定义路径的磁盘空间，而非默认的 `/opt`
- **服务状态**: 状态 API 返回当前安装路径信息
- **最小空间提示**: 安装界面提示最小需要 2GB 可用空间

#### 技术实现

- 新增 UCI 配置项 `openclaw.main.install_path`，默认值为 `/opt`
- 程序会在用户指定路径下自动创建 `openclaw` 目录进行安装
  - 例如：用户输入 `/mnt/data`，实际安装路径为 `/mnt/data/openclaw`
- 所有脚本和配置文件支持从 UCI 读取自定义路径：
  - `openclaw-env`: 通过 `OC_INSTALL_PATH` 环境变量或 UCI 配置
  - `init.d/openclaw`: 启动时从 UCI 读取路径
  - `oc-config.sh`: 支持自定义路径的环境变量
  - `profile.d/openclaw.sh`: SSH 环境变量支持
  - `uci-defaults/99-openclaw`: 首次安装初始化支持


### 感谢

感谢 @hotwa 提供的修改思路和建议。

---

## [2.0.1] - 2026-03-30

### 适配 OpenClaw v2026.3.28

#### 版本变更
- **OC_TESTED_VERSION**: 从 2026.3.13 更新到 2026.3.28
- **磁盘空间要求**: 从 1.5GB 提升到 2GB (OpenClaw v2026.3.28 包体积约 200MB)

#### 兼容性分析
- **Node.js 版本**: v2026.3.28 要求 >= 22.14.0 (降低了要求，从 v2026.3.13 的 >= 22.16.0)
- **入口文件**: 无变化，仍为 `openclaw.mjs`
- **配置 Schema**: 向后兼容，无需迁移
- **API**: 向后兼容

#### 包体积变化
- v2026.3.13: ~94MB (4,730 文件)
- v2026.3.28: ~200MB (19,887 文件)
- 文件数量增加 4x+，包体积增加 2x+

#### 新增 Plugin SDK 导出 (20+)

新增 AI 提供商原生支持 SDK:
- `plugin-sdk/xai` — xAI (Grok) API 支持
- `plugin-sdk/vllm` — vLLM 高性能推理引擎支持
- `plugin-sdk/ollama` — Ollama 本地模型原生 SDK
- `plugin-sdk/openai` — OpenAI 原生 SDK
- `plugin-sdk/sglang` — SGLang 推理引擎支持
- `plugin-sdk/chutes` — Chutes AI 平台支持
- `plugin-sdk/google` — Google AI SDK
- `plugin-sdk/nvidia` — NVIDIA NIM API 支持
- `plugin-sdk/venice` — Venice AI 支持
- `plugin-sdk/minimax` — MiniMax API 原生 SDK
- `plugin-sdk/mistral` — Mistral AI 原生 SDK
- `plugin-sdk/qianfan` — 百度千帆大模型 SDK

新增功能模块 SDK:
- `plugin-sdk/zod` — Zod schema 验证支持
- `plugin-sdk/setup` — 安装配置向导 SDK
- `plugin-sdk/routing` — 模型路由配置 SDK
- `plugin-sdk/speech` — 语音处理 SDK
- `plugin-sdk/browser` — 浏览器自动化 SDK

新增顶级导出:
- `extension-api` — 扩展 API 入口 (用于插件开发)

#### 移除的依赖

以下渠道依赖被移除 (功能整合到核心或不再维护):
- `grammy` — Telegram Bot 框架 (改用内置实现)
- `@grammyjs/runner` — Telegram 运行器
- `@grammyjs/transformer-throttler` — Telegram 限流器
- `@whiskeysockets/baileys` — WhatsApp Web API (改用 matrix-js-sdk)

#### 新增依赖

核心依赖:
- `uuid@^13.0.0` — UUID 生成
- `gaxios@7.1.4` — Google API HTTP 客户端
- `matrix-js-sdk@41.2.0` — Matrix 协议支持 (替代 WhatsApp)
- `@anthropic-ai/vertex-sdk@^0.14.4` — Anthropic Vertex AI 支持

#### 依赖版本升级

核心依赖:
- `ws`: 8.19.0 → 8.20.0
- `hono`: 4.12.7 → 4.12.9
- `file-type`: 21.3.2 → 22.0.0
- `undici`: 7.24.1 → 7.24.6
- `sqlite-vec`: 0.1.7-alpha.2 → 0.1.7

AI/ML 依赖:
- `@mariozechner/pi-ai`: 0.58.0 → 0.63.1
- `@mariozechner/pi-tui`: 0.58.0 → 0.63.1
- `@mariozechner/pi-agent-core`: 0.58.0 → 0.63.1
- `@mariozechner/pi-coding-agent`: 0.58.0 → 0.63.1
- `@modelcontextprotocol/sdk`: 1.27.1 → 1.28.0
- `@agentclientprotocol/sdk`: 0.16.1 → 0.17.0
- `@aws-sdk/client-bedrock`: 3.1009.0 → 3.1019.0

#### pnpm 配置变更

新增 `ignoredBuiltDependencies`:
- `@discordjs/opus` — 跳过构建
- `koffi` — 跳过构建

新增 `onlyBuiltDependencies`:
- `@tloncorp/tlon-skill` — 需要构建

#### 中间版本变更 (v2026.3.22 ~ v2026.3.24)

v2026.3.22:
- Node.js 最低版本从 22.16.0 降低到 22.14.0
- 大量 plugin-sdk 模块重构

v2026.3.23:
- 修复版本发布问题
- 稳定性改进

v2026.3.24:
- 依赖安全更新
- 性能优化

#### 升级建议

1. **磁盘空间**: 确保至少 2GB 可用空间
2. **Node.js**: v22.16.0 完全兼容，无需降级
3. **配置迁移**: 现有配置向后兼容，无需手动干预
4. **备份**: 升级前建议执行 `openclaw backup create --only-config`

## [2.0.0] - 2026-03-16

### 重大变更
- **配置管理菜单重构**: 主菜单采用分组样式，更清晰的导航结构
  - AI 模型配置：配置 AI 模型和提供商、设置活动模型
  - 消息渠道：配置消息渠道 (电报/QQ/飞书)
  - 系统管理：健康检查与状态、查看日志、重启 Gateway
  - 高级选项：高级配置、重置配置、显示当前配置概览
- **新增高级配置菜单**: 独立的高级配置入口，包含：
  - Gateway 端口/绑定地址/运行模式配置
  - 日志级别设置
  - ACP Dispatch 开关
  - 官方完整配置向导入口
  - 原始 JSON 查看/编辑
  - 配置备份导出/导入

### 修复
- **QQ 机器人插件配置名称不匹配** (#XX): OpenClaw v2026.3.13 加强了配置验证，`plugins.allow` 中的插件名称必须与实际安装的插件名完全匹配
  - 问题：旧版本写入的是 `openclaw-qqbot`，但实际插件名是 `@tencent-connect/openclaw-qqbot`
  - 影响：配置验证失败导致 Gateway 启动后立即退出，procd 进入 crash loop 保护
  - 修复：新增 `fix_plugin_config` 函数自动检测并修正不匹配的插件名称
  - 修复：`configure_qq` 安装插件后调用 `ensure_qqbot_plugin_allowed` 确保正确的插件名写入配置
  - 修复：`init.d` 服务启动前自动修复配置中的插件名称
- **安装运行环境报错** (#28): 部分系统缺少 `libstdcpp6` 导致 Node.js 无法运行，安装 pnpm 时卡住
  - 依赖声明新增 `libstdcpp6`，安装时自动拉取 C++ 标准库
  - Node.js 验证逻辑改进：检测到运行失败时提示缺失的库并给出修复命令
- **环境变量路径混乱** (#42): 用户通过 SSH 直接运行 `openclaw` 命令时，CLI 使用默认 `HOME=/root` 导致配置文件和 skills 散落在 `/root/.openclaw/` 而非正确的 `/opt/openclaw/data/.openclaw/`
  - 新增 `/etc/profile.d/openclaw.sh` 全局环境变量脚本，SSH 登录后自动设置正确的 PATH、OPENCLAW_HOME 等变量
  - 升级时自动迁移 `/root/.openclaw/` 下的 skills、sessions、openclaw.json 到正确路径
  - 用户现在可以直接运行 `npm`、`npx`、`openclaw config` 等命令

### 新增
- **全局环境变量**: `/etc/profile.d/openclaw.sh` 为 SSH 用户提供：
  - PATH 包含 Node.js 和 OpenClaw bin 目录
  - OPENCLAW_HOME、OPENCLAW_STATE_DIR、OPENCLAW_CONFIG_PATH 正确指向安装路径
  - `openclaw` 命令别名（当全局安装时）
- **查看日志功能**: 主菜单新增「查看日志」选项，显示最近 100 条 OpenClaw 日志

### 变更
- Makefile 新增 `/etc/profile.d/openclaw.sh` 安装步骤
- 依赖声明新增 `libstdcpp6`
- **飞书 Bot 配置流程优化**: 参考 QQ Bot 实现，大幅简化配置步骤
  - 新增 App ID 格式验证（`cli_xxx` 格式）
  - 新增 App Secret 长度检查
  - 使用 OpenClaw CLI 一键配置（`oc_cmd channels add --channel feishu`）
  - 配置保存后自动验证
  - 新增详细的事件订阅、权限配置、插件安装指引

### 适配 OpenClaw v2026.3.13

#### 升级说明
- **Node.js 版本升级**: 从 22.15.1 升级到 22.16.0 (OpenClaw v2026.3.11+ 最低要求)
- **OpenClaw 版本升级**: 从 v2026.3.8 升级到 v2026.3.13

#### 重要安全修复
- WebSocket 跨站劫持漏洞修复 (GHSA-5wcw-8jjv-m286)
- 设备配对安全增强：切换到短期引导令牌 (GHSA-99qw-6mr3-36qr)
- 命令审批安全加固：Unicode 不可见字符转义、执行检测规范化
- 多渠道 Webhook 安全增强：飞书/LINE/Zalo 签名验证强化

#### 新功能支持
- **Fast Mode**: OpenAI/Anthropic 快速响应模式支持
- **Control UI 重构**: 新版 Dashboard-v2 模块化界面
- **Ollama 本地向导**: 支持本地或云端+本地混合模式
- **Kubernetes 部署**: 新增 K8s 部署清单和文档
- **Docker 时区**: 新增 `OPENCLAW_TZ` 环境变量支持

#### 破坏性变更处理
- **Cron 主动投递收紧**: 升级后建议运行 `openclaw doctor --fix` 迁移旧版 cron 存储
- **插件安全策略**: 禁用隐式工作区插件自动加载，需显式信任决策
- **Node.js 最低版本**: 要求 >= 22.16.0 (已在 openclaw-env 中更新)

#### 配置兼容性
- 现有配置文件完全兼容，无需手动迁移
- 已预设 `gateway.controlUi.dangerouslyDisableDeviceAuth=true` 禁用设备认证
- 已预设 `gateway.controlUi.allowInsecureAuth=true` 允许不安全认证

## [1.0.15] - 2026-03-13

### 修复
- **QQBot 插件 3 层死锁修复**: 解决插件安装后因 uid 权限→安全策略阻止→配置校验失败的连锁问题
  - 自动检测插件 blocked/loaded/目录存在 3 种状态
  - 插件安装后自动 `chown root:root` 修复权限
  - 安装失败但目录存在时不再阻断配置流程

### 新增
- **覆盖安装防护**: 离线安装器在覆盖安装前先停止已有服务，避免文件被占用
- **离线 .run 安装包**: 构建包含 Node.js + OpenClaw + LuCI 插件的全合一自解压包，用户**无需联网**即可完成安装
- **musl 架构支持**: 离线包支持 x86_64-musl、aarch64-musl 两种架构 (OpenWrt/iStoreOS 均使用 musl)
- **依赖预下载脚本** (`scripts/download_deps.sh`): 在构建机上预下载所有离线依赖
- **node_modules 精简**: 自动删除文档、测试、TypeScript 源码等非必要文件，减小 30%+ 体积
- **磁盘空间预检查**: 安装前检测可用空间是否满足 500MB 最低要求
- **架构/libc 自动检测**: 安装时自动校验当前设备是否匹配安装包架构

### 文档
- **README**: 添加离线安装方式（无需联网），更新目录结构

### 变更
- **离线包不依赖 curl/openssl/git**: 离线安装模式下 opkg 注册的依赖简化为 luci-compat + luci-base

## [1.0.14] - 2026-03-12

### 备份管理增强 & QQ 机器人支持

#### 新增
- **备份列表可视化**: LuCI「💾 备份/恢复」对话框现在展示所有备份的结构化列表：
  - 📄 仅配置 / 📦 完整备份 类型标签（从 manifest.json 读取 `onlyConfig` 字段精确判断）
  - 备份时间、文件大小
  - 每个备份支持**单独恢复**和**删除**操作
  - 创建/删除备份后列表自动刷新
- **备份删除 API**: Controller 新增 `action=delete` 操作（含路径穿越安全校验）
- **QQ 机器人配置**: `oc-config.sh` 渠道菜单新增「QQ 机器人」选项（选项 1，推荐国内用户），支持：
  - 自动安装 `@tencent-connect/openclaw-qqbot` 插件
  - App ID / App Secret 输入校验
  - 通过 `openclaw channels add` CLI 一键配置
- **消息渠道状态显示**: 状态面板新增「消息渠道」行，自动检测已配置的渠道（QQ、Telegram、Discord、飞书、Slack）

#### 变更
- **备份恢复**: 从"从最新备份恢复"改为在列表中选择任意备份进行恢复
- **描述文本**: 各页面描述新增"QQ"渠道说明

#### 修复
- **JS 语法错误导致所有按钮失效**: 备份对话框 HTML 被错误地插入 `<script>` 标签内部，导致 JavaScript 语法错误。修复: 在对话框 HTML 前后正确分割 `<script>` 标签

## [1.0.13] - 2026-03-12

### 适配 OpenClaw v2026.3.8 & 新增备份/恢复功能

#### 新增
- **配置备份/恢复**: LuCI 基本设置页「💾 备份/恢复」按钮，弹出对话框支持：
  - 📄 仅配置文件备份（~2KB，包含模型、渠道、插件设置）
  - 📦 完整备份（配置 + 状态数据）
  - 🔄 从最新备份恢复配置（自动重启服务）
- **Shell 备份菜单**: `oc-config.sh` 主菜单新增「8) 💾 备份/还原配置」，支持：
  - 创建仅配置 / 完整备份
  - 验证备份完整性 (`openclaw backup verify`)
  - 列出已有备份文件
  - 从最新备份恢复配置（交互确认 + 自动重启）
- **命令行备份**: `oc-config.sh --backup` 快捷参数，适合 cron 定时任务
- **OpenClaw 版本显示**: 状态面板新增 OpenClaw 版本行（从 package.json 读取）

#### 修复
- **备份文件路径**: 备份文件统一保存到 `~/.openclaw/backups/` 目录（OpenClaw CLI 默认输出到 CWD）
- **完整备份失败**: 含未注册插件的 channel ID 时，`backup create` 因 config invalid 失败；改用 `--no-include-workspace` 跳过工作区发现

#### 变更
- **OC_TESTED_VERSION**: 2026.3.2 → 2026.3.8
- **Control UI iframe 资源查找**: `patch_iframe_headers()` 扩展搜索路径，覆盖 `$NODE_BASE/lib/node_modules`、pnpm 全局存储，并使用 `readlink -f` 解析 v2026.3.8 新增的符号链接资源路径
- **Gateway 入口查找**: `get_oc_entry()` 新增 `readlink -f` 符号链接解析，兼容 v2026.3.8 的 bundled 插件优先级调整
- **配置同步清理**: `sync_uci_to_json()` 自动删除 v2026.3.7/3.8 已废弃的配置字段：
  - `gateway.controlUi.dangerouslyAllowCors`
  - `gateway.controlUi.dangerouslyAllowRemoteConnections`
  - `commands.ownerDisplay`

#### 兼容性说明
- **v2026.3.7 BREAKING CHANGE**: `gateway.auth.mode` 必须显式指定（不再有默认值）。本插件已在 v1.0.3 起始终写入 `"mode": "token"`，无需用户操作
- **v2026.3.8**: Control UI 资源分发改为符号链接方式，本版本已完整适配

## [1.0.12] - 2026-03-11

### 移除 OpenClaw 版本检测 & 修复 BusyBox tar 兼容性

#### 变更
- **「检测升级」按钮**: 不再检查 OpenClaw (npm) 版本，仅检查插件 (luci-app-openclaw) 是否有新版本
- **「检测升级」显示更新内容**: 检测到新插件版本时，直接展示该版本的 Release Notes，告知用户升级了什么
- **状态面板**: 移除「OpenClaw」版本显示行，保留 Node.js 和插件版本
- **内部清理**: 移除 `get_openclaw_version()` 函数、`action_do_update`、`action_upgrade_log` 等已废弃后端 API

#### 修复
- **BusyBox tar 兼容性** (#18, #30): `openclaw-env` 安装 Node.js 时的解压命令优先使用 GNU tar `--strip-components=1`；若不支持则自动回退到 BusyBox tar 兼容方式（解压到临时目录后移动），无需用户手动安装 `tar`
- **插件升级网络错误提示**: 下载后检测文件内容，若 GitHub 返回 `Not Found`（GFW 拦截等情况）则显示明确提示，并附手动下载链接

## [1.0.11] - 2026-03-09

### 修复 Telegram 配对后无法使用的严重 Bug

#### 修复
- **Telegram 配置流程**: Token 保存后强制重启网关（不再可选），确保 Bot Token 立即生效后再进入配对流程
- **Telegram 配对流程**: 配对成功后自动重启网关，确保配对关系立即生效，用户可以直接开始对话

## [1.0.10] - 2026-03-08

### 新增腾讯云大模型 Coding Plan 套餐支持

#### 新增
- **腾讯云 Coding Plan 套餐**: 新增菜单选项 13，支持一键配置腾讯云大模型 Coding Plan 套餐
  - Base URL: `https://api.lkeap.cloud.tencent.com/coding/v3`，Provider: `lkeap`
  - 支持全部 8 个套餐模型: tc-code-latest (智能路由)、hunyuan-t1、hunyuan-turbos、hunyuan-2.0-thinking、hunyuan-2.0-instruct、glm-5、kimi-k2.5、minimax-m2.5
  - 按类别分组展示: 智能推荐 / 推理模型 / 旗舰模型 / 第三方模型

#### 修复
- **Coding Plan 配置信息修正**: 订阅地址更正为官方页面，移除不必要的 Base URL 显示

## [1.0.9] - 2026-03-08

### 插件一键升级 & 百炼模型列表扩充

#### 新增
- **插件一键升级**: LuCI 界面"检测升级"发现新版后，可直接点击"⬆️ 升级插件"按钮完成在线升级
  - 后台自动从 GitHub Releases 下载 `.run` 安装包并执行
  - 实时升级日志显示，带容错处理 (安装过程替换 LuCI 文件导致 API 暂时不可用时自动判定成功)
  - 同时保留"📥 手动下载"链接作为备选
- **百炼按量付费模型列表扩充**: 从 4 个模型扩充至 16 个，按类别分组显示
  - 千问商业版: qwen-max、qwen-plus (Qwen3.5)、qwen-flash (Qwen3.5)、qwen-turbo、qwen-long (1000万Token上下文)
  - 千问Coder: qwen3-coder-plus (100万上下文)、qwen3-coder-flash
  - 推理模型: qwq-plus
  - 千问开源版: qwen3-235b-a22b、qwen3-32b、qwen3-30b-a3b
  - 第三方模型: deepseek-r1、deepseek-v3、kimi-k2.5、glm-5、MiniMax-M2.5

#### 修复
- **CBI 底部按钮未隐藏**: "保存并应用/保存/复位"按钮在基本设置页仍然显示
  - 根因: `m.submit = false` 和 `m.reset = false` 不被 CBI 框架识别
  - 修复: 改为 `m.pageaction = false` (dispatcher.lua 第 294 行检查的正确属性)
- **插件升级后配置管理无法连接**: 升级后 PTY WebSocket 一直转圈 "等待服务就绪"
  - 根因: `.run` 安装器覆盖 `/etc/config/openclaw` 导致 `pty_token` 丢失，PTY 认证失败
  - 修复: 升级时保留用户 UCI 配置 (仅首次安装部署默认配置)；安装后自动重启 PTY 服务

## [1.0.8] - 2026-03-07

### 修复第三方模型配置导致 Gateway 崩溃 & 新增 Coding Plan 套餐支持

#### 修复
- **EACCES 权限错误** (#8): Web PTY 以 root 运行，创建的目录 (`sessions/`, `auth-profiles.json` 等) 归 root 所有，Gateway 以 `openclaw` 用户运行时无法写入，报 `EACCES: permission denied, mkdir`
  - `oc-config.sh`: `auth_set_apikey`、`json_set`、备份目录创建后均执行 `chown openclaw:openclaw`
  - `web-pty.js`: 子进程退出时自动 `chown -R openclaw:openclaw` 整个数据目录
- **第三方模型 404/405 错误** (#11, #13, #14, #15): DeepSeek、xAI Grok、Groq 等 OpenAI 兼容提供商配置后返回 404/405
  - 根因: 这些提供商缺少 `register_custom_provider` 调用，未写入 `baseUrl` 导致 Gateway 请求发到错误地址
  - 修复: 为 DeepSeek、xAI、Groq 快速配置补充 `register_custom_provider` 调用
- **API 类型错误导致 Gateway 崩溃**: `register_custom_provider` 中 `api` 值设为 `openai-chat-completions`，但该值在 OpenClaw v2026.3.2 中不存在
  - 正确值为 `openai-completions`，错误值会导致 Gateway 启动时 JSON schema 校验失败，进入 crash loop
  - 有效 api 类型: `openai-completions` | `openai-responses` | `openai-codex-responses` | `anthropic-messages` | `google-generative-ai` | `github-copilot` | `bedrock-converse-stream` | `ollama`

#### 新增
- **阿里云 Coding Plan 套餐快速配置**: 千问配置菜单新增 Coding Plan 选项 (选项 c，默认推荐)
  - Provider: `bailian`，Base URL: `https://coding.dashscope.aliyuncs.com/v1`
  - 一键注册套餐内全部模型: qwen3.5-plus、qwen3-coder-plus、qwen3-coder-next、qwen3-max、MiniMax-M2.5、glm-5、glm-4.7、kimi-k2.5
  - contextWindow / maxTokens 按阿里云官方文档设定 (最大 100万上下文)
  - 参考: [阿里云 Coding Plan 文档](https://help.aliyun.com/zh/model-studio/openclaw-coding-plan)

#### 变更
- **千问配置菜单重构**: 从 2 种模式扩展为 3 种
  - `a)` Qwen Portal OAuth (官方向导)
  - `b)` 百炼按量付费 API Key (`sk-xxx` + `dashscope.aliyuncs.com`)
  - `c)` Coding Plan 套餐 (`sk-sp-xxx` + `coding.dashscope.aliyuncs.com`) ★ 默认推荐
  - 明确提示两套 API Key / Base URL 不互通
- **`register_custom_provider` 增强**: 新增可选参数 `context_window` (默认 128000) 和 `max_tokens` (默认 32000)

## [1.0.7] - 2026-03-06

### 修复依赖包名错误 & 补充 GNU tar 依赖 (感谢 [@esir](https://github.com/esirplayground) 建议)

#### 修复
- **依赖包名修正**: `util-linux-script` 在 OpenWrt/iStoreOS 软件源中不存在，正确的包名是 `script-utils` (提供 `/usr/bin/script` 命令)。此错误会导致通过 iStore/opkg 安装插件时依赖解析失败
- **补充 GNU tar 依赖**: `openclaw-env` 安装脚本使用 `tar --strip-components=1` 解压 Node.js，但 busybox 内置的 tar 不支持该参数。新增 `tar` (GNU tar) 为必需依赖，确保解压操作正常

#### 变更
- `Makefile`: `LUCI_DEPENDS` 中 `+util-linux-script` → `+script-utils +tar`
- `scripts/build_ipk.sh`: 同步更新 Depends 字段
- `scripts/build_run.sh`: 同步更新 Depends 字段

### 修复重启服务时 Gateway crash loop 端口冲突

#### 修复
- **端口冲突 crash loop**: OpenClaw gateway 的架构是主进程 (`openclaw`) fork 出子进程 (`openclaw-gateway`) 监听端口，restart 时 procd 只杀主进程，子进程退出慢导致新实例端口冲突反复崩溃
  - `stop_service()`: 从空函数改为主动清理 `openclaw-gateway` 子进程 + 等待端口释放 (最长 8 秒)
  - `start_service()`: 启动前预检查端口，清理残留进程后再注册 procd 实例
  - `reload_service()`: stop 和 start 之间增加等待确保内核回收端口
  - LuCI controller: restart 改为先同步 stop 等端口释放，再后台 start
  - procd respawn 间隔从 5s → 10s，降低连续端口冲突概率

## [1.0.6] - 2026-03-06

### 修复 Docker 环境下安装失败 "mkdir: can't create directory: Directory not empty"

#### 修复
- **OverlayFS 兼容性**: iStoreOS/OpenWrt 安装 Docker 后，Docker 的 bind mount (`/overlay/upper/opt/docker`) 导致 OverlayFS 合并视图中 `/opt` 目录完全不可写，所有 `mkdir`/`touch`/`ln` 操作均报 "Directory not empty"
  - 新增 `_oc_fix_opt()` 检测函数，自动检测 `/opt` 是否可写
  - 不可写时自动执行 `mount --bind /overlay/upper/opt /opt` 绕过 OverlayFS 冲突
  - 三重保障: `uci-defaults` (首次安装)、`init.d` (每次开机)、`openclaw-env` (手动操作) 均包含修复逻辑
  - 正常系统 (无 Docker) 不受影响，检测到可写后直接跳过
- **openclaw-env**: 新增 `ensure_mkdir()` 安全目录创建函数，替代所有裸 `mkdir -p` 调用

## [1.0.5] - 2026-03-05

### 修复配置管理页面 "spawn script ENOENT" 启动失败 (#3, #4)

#### 修复
- **Web PTY 启动失败**: `web-pty.js` 硬编码依赖 `script` 命令 (来自 `util-linux-script`)，但部分 OpenWrt 固件默认不包含该命令，导致 `spawn script ENOENT` 错误并无限循环重启
  - 新增 `script` 命令自动检测，不存在时回退到 `sh` 直接执行 `oc-config.sh`
  - 新增连续失败计数器 (最多 5 次)，防止启动失败时的无限重试循环
  - 失败时向用户终端显示明确的错误提示和修复命令
- **Makefile 依赖补全**: `LUCI_DEPENDS` 新增 `+util-linux-script`，确保新安装自动拉取 `script` 命令

## [1.0.4] - 2026-03-05

### 适配 OpenClaw 2026.3.2

#### 破坏性变更修复
- **tools.profile 默认值变更**: 2026.3.2 将 `tools.profile` 默认从 `coding` 改为 `messaging`
  - `sync_uci_to_json()` 每次启动强制写入 `tools.profile=coding`
  - `openclaw-env init_openclaw()` onboard 命令添加 `--tools-profile coding`
  - `openclaw-env do_factory_reset()` onboard 命令添加 `--tools-profile coding`
  - `oc-config.sh` 工厂重置 onboard 命令添加 `--tools-profile coding`
  - `oc-config.sh` 工厂重置配置写入新增 `tools.profile=coding`
- **ACP dispatch 默认启用**: 2026.3.2 默认开启 ACP dispatch，路由器内存有限可能导致 OOM
  - `sync_uci_to_json()` 每次启动强制写入 `acp.dispatch.enabled=false`
  - `openclaw-env do_factory_reset()` 配置写入新增 `acp.dispatch.enabled=false`
  - `oc-config.sh` 工厂重置配置写入新增 `acp.dispatch.enabled=false`

#### 新增
- 健康检查集成 `openclaw config validate --json` 官方配置验证命令
- 健康检查新增 `gateway health --json` CLI 深度检查 (v2026.3.2 HTTP `/health` 已被 SPA 接管)

#### 修复
- **Ollama 配置适配**: `api` 从废弃的 `openai-chat-completions` 改为原生 `ollama` API 类型
- **Ollama baseUrl 格式**: 去掉 `/v1` 后缀，使用官方原生地址格式 (`http://host:11434`)
- **Ollama apiKey 对齐**: 从 `ollama` 改为官方默认值 `ollama-local`
- **启动自动迁移**: `sync_uci_to_json` 自动将旧版 Ollama 配置迁移到 v2026.3.2 格式

#### 改进
- 配置管理页面移除「菜单功能说明」信息框，减少视觉干扰
- `OC_TESTED_VERSION` 更新至 `2026.3.2`

## [1.0.3] - 2026-03-05

### 修复
- **P0** 配置管理写入错误的 JSON 路径导致 Gateway 崩溃且无法恢复 (#1)
  - `json_set models.openai.apiKey` 在 `openclaw.json` 创建了非法的顶层 `models` 键
  - OpenClaw 2026.3.1 严格校验配置 schema，拒绝启动并报 `Unknown config keys: models.openai`
  - 修复: API Key 改写入 `auth-profiles.json`，模型注册到 `agents.defaults.models`
  - 影响: 所有 11 个供应商的快速配置 (OpenAI/Anthropic/Gemini/OpenRouter/DeepSeek/GitHub Copilot/Qwen/xAI/Groq/SiliconFlow/自定义)
- **P0** 恢复默认配置 → "清除模型配置" 未清理 `auth-profiles.json` 认证信息
- **P1** 健康检查新增自动修复: 检测并移除旧版错误写入的顶层 `models` 无效键
- **P1** `set_active_model` 手动切换模型时未注册到 `agents.defaults.models`

### 新增
- **Ollama 本地模型支持**: 快速配置菜单新增 Ollama 选项 (12)，支持 localhost/局域网连接、自动检测连通性、自动列出已安装模型、兼容 OpenAI chat completions 格式
- `openclaw-env factory-reset` 非交互式恢复出厂设置命令
- `auth_set_apikey` 函数: 正确写入 API Key 到 `auth-profiles.json`
- `register_and_set_model` 函数: 注册模型到 `agents.defaults.models` 并设为默认
- `register_custom_provider` 函数: 为需要 `baseUrl` 的 OpenAI 兼容供应商注册 `models.providers`
- 「检测升级」同时检查 OpenClaw 和**插件版本** (通过 GitHub API 获取最新 release)
- 页面加载时自动静默检查更新，有新版本时「检测升级」按钮显示橙色小红点提醒
- 状态面板显示当前安装的插件版本号
- 构建/安装流程部署 `VERSION` 文件到 `/usr/share/openclaw/VERSION`
- `openclaw-env setup` 安装环境时自动安装 Gemini CLI (Google OAuth 依赖)

### 改进
- 使用指南顺序调整: ② 配置管理 → ③ Web 控制台 (首次使用更合理的引导顺序)
- Gemini CLI 安装从配置向导选项 1 移至环境安装阶段，避免进入向导时临时等待

## [1.0.2] - 2026-03-02

### 修复
- **P0** ARM64 musl: Gateway 崩溃循环 — `process.execPath` 返回 musl 链接器路径导致 `child_process.fork()` 失败
  - 使用 `patchelf` 直接修改 node ELF 二进制的 interpreter 和 rpath，替代 ld-musl wrapper 方案
  - 子进程通过 `process.execPath` fork 时可正确找到 node 二进制
- **P0** ARM64 musl: Unicode property escapes 正则失败 (`\p{Emoji_Presentation}`) — 缺少 `NODE_ICU_DATA` 环境变量
  - init.d、openclaw-env、oc-config.sh 所有入口均添加 `NODE_ICU_DATA` 环境变量

### 改进
- `build-node-musl.sh` 构建验证阶段新增 `process.execPath` 输出检查

## [1.0.1] - 2026-03-02

### 修复
- **P0** web-pty.js `loadAuthToken` 读取错误的 UCI key `luci_token` → `pty_token`
- **P0** init.d `get_oc_entry()` 管道子 shell 导致返回值丢失，改用临时文件重定向
- **P1** Gateway procd respawn 无限重试 (`3600 5 0`) → 限制最多 5 次 (`3600 5 5`)
- **P1** Telegram 配对流程管道子 shell 变量丢失，改用临时文件避免子 shell
- **P1** `openclaw.lua` PID 提取 `sed` 正则不可靠，改用 `awk` + `split`
- **P2** init.d 和 uci-defaults 弱 token fallback (`echo "auto_$(date +%s)"`) → `dd if=/dev/urandom`
- **P2** `oc-config.sh` 恢复出厂 `timeout` 命令可能不存在，添加 `command -v` 检查和降级方案
- **P2** web-pty.js SIGTERM 不清理 HTTPS server，统一 `shutdown()` 函数

### 新增
- GitHub Copilot 配置新增 OAuth 授权登录方式 (通过 `copilot-proxy` 插件)
- `uci-defaults` 首次安装时自动生成 `pty_token`
- Web 控制台和状态面板显示当前活跃模型名称

### 改进
- Qwen 使用 `models.dashscope` 键名、SiliconFlow 使用 `models.siliconflow`，避免 `models.custom` 键冲突
- `get_openclaw_version()` 从 `package.json` 读取版本号，不再每次启动 Node.js 进程
- PTY 终端 WebSocket 重连策略改为无限重连 (`MAX_RETRY=Infinity`)
- Makefile `PKG_VERSION` 从 `VERSION` 文件动态读取

## [1.0.0] - 2026-03-02

### 新增
- LuCI 管理界面：基本设置、配置管理（Web 终端）、Web 控制台
- 一键安装 Node.js + OpenClaw 运行环境
- 支持 x86_64 和 aarch64 架构，glibc / musl 自动检测
- 支持 12+ AI 模型提供商配置向导
- 支持 Telegram / Discord / 飞书 / Slack 消息渠道
- `.run` 自解压包和 `.ipk` 安装包两种分发方式
- OpenWrt SDK feeds 集成支持
- GitHub Actions 自动构建与发布

### 安全
- WebSocket PTY 服务添加 token 认证
- WebSocket 最大并发会话限制（默认 5）
- PTY 服务默认绑定 127.0.0.1，不对外暴露
- Token 不再嵌入 HTML 源码，改为 AJAX 动态获取
- sync_uci_to_json 通过环境变量传递 token，避免 ps 泄露
- 所有渠道 Token 输入统一 sanitize_input 清洗

### 修复
- Telegram Bot Token 粘贴时被 bracketed paste 转义序列污染
- Web PTY 终端粘贴包含 ANSI 转义序列问题
- 恢复出厂配置流程异常退出
- Gemini CLI OAuth 登录在 OpenWrt 上失败
- init.d status_service() 在无 netstat 的系统上报错
- Makefile 损坏导致 OpenWrt SDK 编译失败

### 改进
- 所有 AI 提供商模型列表更新到最新版本
- UID/GID 动态分配，避免与已有系统用户冲突
- 版本号统一由 VERSION 文件管理
- README.md 完善安装说明、FAQ 和项目结构
