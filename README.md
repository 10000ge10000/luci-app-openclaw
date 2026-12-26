# luci-app-openclaw

[![Bilibili](https://img.shields.io/badge/B%E7%AB%99-59438380-00a1d6?logo=bilibili)](https://space.bilibili.com/59438380)
[![Blog](https://img.shields.io/badge/Blog-910501.xyz-orange)](https://blog.910501.xyz/)
[![Build & Release](https://github.com/10000ge10000/luci-app-openclaw/actions/workflows/build.yml/badge.svg)](https://github.com/10000ge10000/luci-app-openclaw/actions/workflows/build.yml)
[![License: GPL-3.0](https://img.shields.io/badge/License-GPL--3.0-blue.svg)](LICENSE)

[OpenClaw](https://github.com/openclaw/openclaw) AI 网关的 OpenWrt LuCI 管理插件。

在路由器上运行 OpenClaw，通过 LuCI 管理界面完成安装、配置和服务管理。

<div align="center">
  <img src="docs/images/2.png" alt="OpenClaw LuCI 管理界面" width="800" style="border-radius:8px;" />
</div>

**系统要求**

| 项目 | 要求 |
|------|------|
| 架构 | x86_64 或 aarch64 (ARM64) |
| C 库 | OpenWrt 常用的 musl，本次真机验证为 x86_64 |
| 依赖 | luci-compat、luci-base、curl、openssl-util、script-utils、tar、libstdcpp6 |
| 存储 | 在线初装至少空出 **2 GiB**，升级核心至少空出 **1 GiB**。另给备份和插件留空间 |
| 内存 | 推荐 **2 GiB 以上**，多渠道或同时运行其他服务时建议 4 GiB。LuCI 的 1 GiB 初装检查只判断最低要求 |

**v2.4.0 适配版本**

| 组件 | 默认版本 | 说明 |
|------|----------|------|
| OpenClaw | `2026.11.35` | 默认 `extended-stable` 通道，`latest` 通道已验证 `2026.12.21`。旧版可继续锁定 |
| Node.js | `24.24.0` | 包含 [Node.js 12 月安全更新](https://nodejs.org/en/blog/release/v24.24.0)，兼容矩阵内的新旧核心 |
| 微信插件 | `@tencent-weixin/openclaw-weixin` | 当前安装版本 `2.4.10`，以运行时渠道加载结果判断安装是否成功 |

**单独升级 LuCI 插件会保留已有 Node.js 和 OpenClaw 核心。** 想升级核心，请先下载一份「配置 + 状态数据」备份，再点「检测升级」。[本版验收记录](docs/RELEASE_CHECK_2.4.0.md)列出了测试环境、结果和未验证的场景。

### 运行时与架构说明

musl 设备优先下载 [unofficial-builds](https://unofficial-builds.nodejs.org/) 的 Node.js 构建。x86_64 还可使用 Node.js 发布站的 musl 包，ARM64 可以从与管理插件同版本的 Release 下载备用包。下载后按对应来源的 SHA256 校验，安装器会在切换前检查架构、版本、Unicode 和 npm。

### 发布通道与版本

插件把「上游已发布」和「本插件已验证」分开记录。上游版本通过 npm dist-tags 实时查询。已验证版本写在 `openclaw-compat.json`，包含 `engines`、生命周期脚本和 tarball `integrity`，安装时逐项比对。

| 选项 | 安装什么 |
|------|----------|
| `extended-stable`（默认） | 该通道的已验证版本，只接收修复，适合路由器长期运行 |
| `latest` | 该通道的已验证版本，功能更新快 |
| 锁定版本 | 指定版本，配置项 `openclaw.main.pin_version` |
| 允许安装未验证版本 | 上游最新版或矩阵外的锁定版本。生命周期脚本必须与已验证版本一致，否则仍会拒绝。兼容性由你自行承担 |

上游有更新但插件还没验证时，「检测升级」只提示，不会自动安装。可以在 LuCI 基本设置里选择通道，也可以在以下命令中选择一条执行。

```bash
OC_CHANNEL=latest openclaw-env upgrade
OC_VERSION=2026.9.36 openclaw-env upgrade
OC_CHANNEL=latest OC_ALLOW_UNVERIFIED=1 openclaw-env upgrade
```

版本的验证范围记录在 `openclaw-compat.json` 的 `verification` 字段里，`device` 为 `null` 表示还没有真机验证记录。

## 📦 安装

### 方式一：.run 自解压包（推荐）

到 [Releases](https://github.com/10000ge10000/luci-app-openclaw/releases/latest) 下载同一版本的 `.run` 和 `SHA256SUMS`，上传到路由器的 `/tmp`。下面以 v2.4.0 为例。

```sh
cd /tmp
grep '  luci-app-openclaw_2\.4\.0\.run$' SHA256SUMS | sha256sum -c - &&
  sh luci-app-openclaw_2.4.0.run
```

- **opkg 固件**由 opkg 安装内嵌的 `.ipk`。如果看到 `resolve_conffiles`，检查它是否说明原配置已保留，新版默认配置写到了 `/etc/config/openclaw-opkg`。
- **apk 固件**由 apk 安装所需依赖，再由 `.run` 写入管理插件文件。插件本身没有注册为原生 `.apk` 包。后续仍用 `.run` 更新。
- 安装器先查本地依赖，只在缺包时尝试联网补装。补装失败会停止，请检查软件源、架构和空间。安装成功后刷新 LuCI，进入「服务 → OpenClaw」。

### 方式二：.ipk 安装（仅 opkg 固件）

在同一份 Release 下载 `.ipk` 和 `SHA256SUMS`，放入 `/tmp`。如果尚未安装依赖，请先更新软件包索引，或改用上面的 `.run`。

```sh
cd /tmp
grep '  luci-app-openclaw_2\.4\.0-1_all\.ipk$' SHA256SUMS | sha256sum -c - &&
  opkg install ./luci-app-openclaw_2.4.0-1_all.ipk
```

### 方式三：集成到固件编译

适用于自行编译固件或使用在线编译平台的用户。

```bash
cd /path/to/openwrt

# 添加 feeds
echo "src-git openclaw https://github.com/10000ge10000/luci-app-openclaw.git" >> feeds.conf.default

# 更新安装
./scripts/feeds update -a
./scripts/feeds install -a

# 选择插件
make menuconfig
# LuCI → Applications → luci-app-openclaw

# 编译
make package/luci-app-openclaw/compile V=s
```

使用 OpenWrt SDK 单独编译：

```bash
git clone https://github.com/10000ge10000/luci-app-openclaw.git package/luci-app-openclaw
make defconfig
make package/luci-app-openclaw/compile V=s
find bin/ -name "luci-app-openclaw*.ipk"
```


## 🔰 首次使用

1. 打开 LuCI → 服务 → OpenClaw，点击「安装运行环境」
2. 安装完成后服务会自动启动，点击「刷新页面」查看状态
3. 进入「Web 控制台」，点击「在新窗口打开控制台」添加 AI 模型和 API Key
4. 进入「配置管理」可使用向导配置消息渠道

> OpenClaw 官方控制台响应头固定为 `X-Frame-Options: DENY`，浏览器不允许把它嵌入 LuCI 页面，所以只能在独立窗口中打开。
> 首次打开若提示需要设备配对，回到 LuCI「Web 控制台」页点击「📱 设备配对」批准，再刷新控制台窗口即可。

## 自定义安装路径

UCI 字段仍然是 `openclaw.main.install_path`，语义为基础目录。例如：

```bash
uci set openclaw.main.install_path='/mnt/data'
uci commit openclaw
openclaw-env setup
```

实际运行目录会固定展开为 `/mnt/data/openclaw`。如果误填 `/mnt/data/openclaw`，插件会自动规范化为 `/mnt/data`，不会再拼成 `/mnt/data/openclaw/openclaw`。

安装前请用 `df -h /mnt/data` 确认外置盘已挂载，避免写到根分区。插件会检测路径能否写入和所在分区的可用空间。仅修改安装路径不会迁移原来的数据。

## 预放置安装（安装时整机重启的设备）

[#113](https://github.com/10000ge10000/luci-app-openclaw/issues/113) 报告了 IPQ60xx 设备在安装过程中整机重启的情况。v2.4.0 减少了预检时的临时文件和内存占用，正式安装依赖时仍要写入大量小文件。如果设备在集中写入时重启，可以在电脑上准备好文件，限速拷贝到路由器，再让插件做初始化。

**1. 选择存储位置**：优先选独立的 ext4 分区（如 eMMC 上的 `/opt`）。不要选 tmpfs 或 overlay。#113 的实测中，USB 盘上的 ext4 因日志和元数据写放大，反而比 eMMC 更容易触发复位。

**2. 在电脑上准备文件**（以 macOS 准备 arm64 musl 包为例，版本与插件默认版本保持一致。测试机上 `2026.11.35` 连同依赖占约 627 MiB，尚未计入 Node.js 和数据目录）：

```bash
# Node.js 运行时：musl 设备使用 unofficial-builds 的 musl 构建
mirror=https://unofficial-builds.nodejs.org/download/release/v24.24.0
archive=node-v24.24.0-linux-arm64-musl.tar.xz
curl -fLO "$mirror/$archive" &&
  curl -fsSL "$mirror/SHASUMS256.txt" | grep -F "$archive" | shasum -a 256 -c - &&
  tar xJf "$archive" && mv "${archive%.tar.xz}" node

# OpenClaw 及其依赖：按目标平台解析依赖树
npm install -g openclaw@2026.11.35 --prefix ./global \
  --os=linux --cpu=arm64 --libc=musl --ignore-scripts --omit=optional
```

**3. 限速拷贝到路由器**：目录结构必须是 `<安装目录>/openclaw/node/bin/node` 和 `<安装目录>/openclaw/global/lib/node_modules/openclaw/openclaw.mjs`（插件按这两个路径识别已安装的运行环境）。拷贝时请限速，例如 `scp -l 16000 -r`（约 2MB/s）；路由器的 SSH 不支持 SFTP 时加 `-O`。不要先拷贝压缩包再到路由器上解压，解压本身就会触发复位。

**4. 在路由器上完成初始化**：

```bash
uci set openclaw.main.install_path='/opt'
uci commit openclaw
openclaw-env setup
```

`setup` 识别到程序文件已就位、但还没有 `openclaw.json` 时，只会创建 `openclaw` 系统用户、校验 Node.js 版本、执行初始化，不下载、不解压任何文件。完成后在 LuCI → 服务 → OpenClaw 中启用服务，首次启动时会生成 `openclaw.json`。

> 限制说明：在线安装会在受控环境中执行经过校验的 OpenClaw `preinstall` / `postinstall` 脚本，预放置时用的是 `--ignore-scripts`，这两步不会执行。#113 的实测组合是 Node.js 22 + OpenClaw 2026.9.1，这个组合 `setup` 仍然接受；上面的新版本组合还没有在这类设备上验证过，请自行确认。`openclaw-env setup-offline <目录>` 是给 `.run` 离线安装器用的，它仍会在路由器上解压压缩包，不适合这类设备。

## 微信插件依赖

官方插件只声明了核心版本下限，旧插件在新核心上能装上但渠道会反复崩溃，所以每个已验证核心要求的最低插件版本记录在 `openclaw-compat.json` 里。`2026.9.x` 要求 `2.4.9` 及以上，`2026.10.9`、`2026.11.35` 和 `2026.12.21` 要求 `2.4.10` 及以上。升级核心时会检查已启用的微信插件，结果见升级报告的 `WECHAT` 一行。

微信渠道安装前会检查：

- `openclaw` 系统用户是否存在，不存在时自动创建
- `python3` 是否已安装，缺失时通过 opkg 或 apk 安装 `python3-light`
- npm cache、tmp、OpenClaw 数据目录是否可由 `openclaw` 用户写入
- 路由器到 `https://ilinkai.weixin.qq.com` 的 TLS/超时状态
- 官方插件的 npm 安装记录、启用状态和 `plugins inspect --runtime --json` 返回的渠道能力
- 旧渠道名 `weixin` 会迁移为 `openclaw-weixin`

如自动安装失败，可手动安装：

```bash
# opkg 固件
opkg update && opkg install python3-light
# apk 固件
apk update && apk add python3-light
```

微信配对推荐流程：

1. 在 LuCI「微信配置」页点击「安装/重新安装插件」。
2. 插件安装成功后点击「登录账号」。
3. 页面出现链接后，先点击打开链接，再用微信「扫一扫」扫码。
4. 等待页面提示登录成功，网关会重新加载微信账号。
5. 用微信给网关发一条测试消息，确认能触发 AI 回复。

常见失败原因：

- 二维码过期：重新点击「登录账号」生成新链接。
- 微信账号触发安全风控：更换常用设备/常用网络后再扫码，或换账号测试。
- 路由器网络异常：检查日志中的 `微信接口连通性检查`，重点看 TLS、timeout、DNS。
- 插件注册缺失：重新安装插件，启动时也会自动补齐 `openclaw-weixin` 配置。
- 目录权限错误：按页面日志提示修复 OpenClaw 数据目录权限。

## AI 模型配置

LuCI →「配置管理」里的交互式菜单和无 TTY 时的传统 Shell 菜单功能相同，共用同一个后端（`oc-providers.js`）和同一份目录（`provider-catalog.json`）。

| 按键 | 功能 |
|------|------|
| `q` | 常用 Provider 快速配置 |
| `1` | 官方 API（按量付费）：OpenAI、Claude、Gemini、DeepSeek、千问、智谱等 |
| `2` | 订阅套餐、Coding Plan、账号登录：百炼、GLM、Kimi Code、Copilot 等 |
| `3` | 聚合平台与自定义 API：OpenRouter、硅基流动、OpenAI / Anthropic 兼容接口 |
| `4` | 本地与局域网模型：Ollama、vLLM、LM Studio |
| `5` | 查看模型与认证状态（已脱敏） |
| `6` / `7` | 切换默认模型 / 管理备用模型（fallback） |
| `8` | 连通性测试 |
| `9` | 删除凭据或 Provider |
| `w` | 官方完整配置向导 |

选模型时有三个来源，上游发布新模型后通常不必升级插件：

1. **精选模型**：内置在目录里，离线可用，并注明核实时依据的 OpenClaw 版本。
2. **从 OpenClaw 获取完整列表**：调用 `openclaw models list`，失败时依次回落到 `--refresh` 和本地缓存，并显示真实原因。
3. **手动输入模型 ID**：始终保留。

使用时注意：

- **能查到模型不等于账号有权调用。** 列表只代表上游登记过这个模型，要确认账号能否调用请用连通性测试。它会发出真实请求，可能消耗少量 token。Gateway 运行时走 `models.probe`，不会中断服务。
- **凭据不写入 `auth-profiles.json`。** 该文件已被上游退役，Key 由官方 CLI 存入 `state/openclaw.sqlite`。Key 通过环境变量或标准输入传递，不进命令行参数，也不显示在菜单输出里。自定义 Provider 的 Key 按上游设计以明文保存在 `openclaw.json` 的 `models.providers` 下，备份文件里也有，请妥善保管。
- **不会覆盖已有配置。** 新增 Provider 默认保留当前默认模型，已有凭据原地更新。同一 ID 的自定义 Provider 只追加模型，Base URL 不同时拒绝。配置文件损坏时直接中止，原文件不变。
- **部分 Provider 需要官方插件。** 菜单会先询问，同意后才从 npm 安装与核心版本匹配的 `@openclaw/*-provider`。
- Vercel AI Gateway 在两个新通道中都需要另选默认模型。保存凭据后，如果没有显示默认模型，请从实时列表中选择或手动输入模型 ID。
- **OAuth 和设备码登录**（Copilot、Codex、MiniMax）只透传官方流程，维护者没有用真实账号验证过，菜单里有标注。

## 备份与恢复

LuCI → 服务 → OpenClaw →「💾 备份/恢复」：

- **创建**：「仅配置文件」只包含 `openclaw.json`（模型、渠道、插件设置）；「配置 + 状态数据」还包含会话等状态数据。
- **下载**：列表中每份备份都可以下载到电脑保存。备份里有 API Key，请妥善保管。
- **上传与恢复**：重装或配置损坏后，上传之前下载的 `*-openclaw-backup.tar.gz`（上限 20MB），再在列表中点「恢复」即可。恢复前，当前配置会另存为 `openclaw.json.pre-restore`。

恢复只会写入 OpenClaw 状态目录（如 `/opt/openclaw/data/.openclaw`）。上传的备份不能包含状态目录之外的文件或链接，否则会被拒绝。插件会在停止服务前检查归档、解压到临时目录并解析配置。仅配置恢复不会替换数据库。完整恢复会合并归档文件，并保留归档没有包含的工作区文件。备份可能不包含全部工作区和 npm 依赖，请另存重要工作文件。

## 诊断与修复

LuCI → 服务 → OpenClaw →「🩺 诊断」：以 openclaw 用户运行 `openclaw doctor --lint`，只做检查，不改配置，结果按「错误 / 警告 / 提示」列出，并附上官方给的处理建议。有些条目只是安全提醒，比如网关对局域网开放、`openclaw.json` 里有明文 token，不一定要处理。

诊断面板里的「🛠️ 修复」会重启服务，由启动脚本以 openclaw 用户执行 `openclaw doctor --fix`，之后照常校验配置、修正目录权限、同步 token，网关恢复后页面会自动再诊断一次。`doctor --fix` 会按官方建议改写 `openclaw.json`，可能删除无效或过时的配置项，修复前建议先备份。安装或升级进行中时不能修复。

`doctor --lint` 需要较新的 OpenClaw 核心（`2026.9.36` 已验证可用）。核心太旧时页面会提示，可以改用「配置管理」终端菜单里的健康检查。

## 启动失败或退出码 127

在路由器上运行下面两条只读命令。第一条会用 `openclaw` 服务账号实际执行 Node.js，输出架构、逐级目录权限和挂载选项。第二条查看服务状态。

```sh
/etc/init.d/openclaw check_exec
/etc/init.d/openclaw status_service
```

退出码 127 本身不能确定原因。如果提示 `Permission denied`，先检查上级目录能否进入、分区是否带 `noexec`。如果提示文件不存在，请核对安装路径、架构和运行库。反馈时只贴相关报错，隐去账号、私有路径、地址和凭据，不要贴完整配置。

## 网关只监听本机时打开控制台

「Web 控制台」会按实际监听地址提示。网关只监听 `loopback` 时，局域网不能直接访问路由器的网关端口。请在电脑上执行页面给出的 SSH 隧道命令，保留 SSH 窗口，再打开 `http://127.0.0.1:18790/`。本机隧道和自定义 HTTPS 地址不会自动带上网关 Token。

查看当前管理设置可运行 `uci -q get openclaw.main.bind`。正常启动时，插件会把 UCI 的端口和绑定方式同步到 `openclaw.json`。需要长期变更时请在「配置管理」菜单或 UCI 修改并重启 OpenClaw。只需本机或隧道访问时，可以继续使用 `loopback`。

## 已知说明

- OpenClaw 的 diagnostic heartbeat 可能在日志中出现类似周期性探测记录。它不是一次真实用户对话请求；如需降低噪音，优先在 OpenClaw 配置或日志采集侧降低诊断日志级别，不建议直接修改模型调用逻辑。
- 配置管理界面依赖 `oc-config-interactive.js`；若该文件缺失（例如自行裁剪打包清单），
  界面会静默回落到功能较少的传统数字菜单。`tests/test_packaging_parity.sh` 会校验
  三条打包路径的文件清单一致性。
- 当前仓库提供源码、OpenWrt feeds 集成方式、本地 `.run` / `.ipk` 构建脚本入口；推送 `v*` 标签后 CI 会自动构建并发布 Release 产物。

## 📂 目录结构

```
luci-app-openclaw/
├── Makefile                          # OpenWrt 包定义
├── luasrc/
│   ├── controller/openclaw.lua       # LuCI 路由和 API
│   ├── openclaw/paths.lua            # 路径规范化与安全校验
│   ├── model/cbi/openclaw/basic.lua  # 主页面
│   └── view/openclaw/
│       ├── status.htm                # 状态面板
│       ├── advanced.htm              # 配置管理（终端）
│       ├── console.htm               # Web 控制台
│       └── wechat.htm                # 微信渠道向导
├── root/
│   ├── etc/
│   │   ├── config/openclaw           # UCI 配置
│   │   ├── init.d/openclaw           # 服务脚本
│   │   └── uci-defaults/99-openclaw  # 初始化脚本
│   └── usr/
│       ├── libexec/                  # 共享 shell helper
│       ├── bin/openclaw-env          # 环境管理工具
│       └── share/openclaw/
│           ├── oc-config.sh          # 配置管理入口（无 TTY 时的回退菜单）
│           ├── oc-config-interactive.js  # 交互式配置菜单（默认路径）
│           ├── oc-menu-engine.js     # 方向键菜单引擎
│           ├── oc-providers.js       # 模型与凭据配置后端（两套菜单共用）
│           ├── oc-config-fixups.js   # 启动和升级前迁移旧版配置字段
│           ├── provider-catalog.json # Provider 目录与精选模型（唯一数据源）
│           ├── openclaw-compat.json  # 发布通道与已验证版本矩阵
│           ├── openclaw-package-contract.js  # 安装包与运行时契约校验
│           ├── web-pty.js            # Web PTY 服务
│           └── ui/                   # 配置终端前端资源
├── scripts/
│   ├── build_ipk.sh                  # 本地 IPK 构建
│   ├── build_run.sh                  # .run 安装包构建
│   ├── gen-release-body.sh           # Release 说明生成
│   └── build-node-musl.sh            # 转发并校验 Node.js arm64 musl 兜底资产
├── tests/                            # 契约测试（sh tests/run_all.sh）
└── .github/workflows/
    ├── build.yml                     # 在线构建 + 发布
    └── build-node-musl.yml           # Node.js musl 构建
```

## 🤝 贡献

欢迎提交 Issue 和 Pull Request！

## 📄 License

[GPL-3.0](LICENSE)
