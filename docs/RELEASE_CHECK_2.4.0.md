# v2.4.0 验收记录

2026-12-26，从 v2.3.2（`4046dfd`）升级。Kwrt x86_64 真机保留原核心、Node.js 和两份配置，升级插件后完成了 OpenClaw 重启及 LuCI 验收。两个新核心分别在独立目录中验证。原帖 LEDE 设备和 ARM64 实机仍需单独复测。

## 复现与修复

| 现象 | 复现证据 | 处理及回归 |
| --- | --- | --- |
| [#108](https://github.com/10000ge10000/luci-app-openclaw/issues/108) 控制台拒绝连接 | 旧脚本中的引号打断了传给 `node -e` 的代码。给 UCI 和 JSON 设置不同端口和绑定方式，命令返回 0，文件仍是旧值。仅单测 JavaScript 片段发现不了这个问题 | 改用独立脚本写配置。回归测试通过 shell 运行完整同步函数。LuCI 按实际监听地址决定入口，回环模式显示 SSH 隧道命令 |
| [#108 的依赖反馈](https://github.com/10000ge10000/luci-app-openclaw/issues/108#issuecomment-7766021057) | 在已装齐七项依赖的 apk 环境运行 v2.3.2 发布包的检查段，七项都被报为缺失。该场景能重现相同提示，尚未确认反馈者的固件类型 | 按本地包管理器查询，缺什么装什么，安装后复查。opkg 安装内嵌的原生包，apk 只负责依赖，插件由 `.run` 解出 |
| [#114](https://github.com/10000ge10000/luci-app-openclaw/issues/114) 退出码 127 | 在 Kwrt 的独立 procd 实例中限制服务用户进入上级目录，Node 无法启动，退出码 127。只读诊断能显示权限问题且不改目录模式。修正后同一实例返回 0 | 启动时以服务用户实际试跑。新增 `check_exec`，记录启动阶段的具体失败原因。不能凭 127 断定原帖 LEDE 机器的根因 |
| [#109](https://github.com/10000ge10000/luci-app-openclaw/issues/109) npm 损坏 | 只看 `node --version` 无法确认 npm、架构和 Unicode 能力。隔离测试中，错误架构的候选目录不能替换旧运行时 | 在安装分区中先解压、检查 Node 与 npm 再切换，异常时保留原运行时 |
| [#111](https://github.com/10000ge10000/luci-app-openclaw/issues/111) 备份和恢复 | 实际归档截去末尾 8 字节后，tar 仍列出全部 22 项，退出码为 2。另一份上游备份声明不含 workspace，归档里仍有部分工作区文件 | 检查退出状态和上传长度，解压及配置校验完成后才停服务。覆盖同名文件，保留未归档文件。模拟复制失败、切换失败和复位失败，确认旧数据仍可找回 |
| 微信和模型插件安装失败 | 新版核心默认安装来源变化，未带 `npm:` 的命令配合 `--pin` 会报错 | 显式使用 npm，官方模型插件匹配已安装核心版本。微信核对渠道是否在运行时加载，不能只看启用开关 |

## 测试范围

### 插件与固件

- **本地**运行 `sh tests/run_all.sh`，50 项通过，0 项失败，已启用 Lua 5.1。修复了原有测试在 macOS 上的错误输出和打包检查失效问题。GitHub Linux 和 ARM64 QEMU 的实际结果以[构建记录](https://github.com/10000ge10000/luci-app-openclaw/actions/workflows/build.yml)为准。
- **Kwrt 25.12-SNAPSHOT，x86_64，musl，opkg**。原环境为管理插件 2.3.2、Node.js 24.22.2、OpenClaw 2026.9.36。用 `.run` 升级，再用同版本 `.ipk` 复装验证终端更新。配置文件和插件生成的 UCI 备份权限为 600。UCI、网关 JSON 在升级及重启前后逐字节相同。重复启动没有更换两个服务进程，更新终端脚本后只重载终端实例。重启 OpenClaw 约 25 秒后，网关 `/health`、`/readyz` 和配置终端 `/health` 均通过。
- **LuCI**。独立 Chrome 登录实机，检查状态、版本检测、实际 LAN 网关入口和终端连接。WebSocket 已收到数据。另在浏览器中把状态响应模拟成 `loopback`，确认隧道按钮不带凭据。只读诊断运行 37 项，0 个错误、2 条警告，涉及网关凭据明文保存和局域网监听。保留设备既有访问方式。
- **官方根文件系统**。OpenWrt 24.10.8（opkg）与 25.12.7（apk）分别用 x86_64 chroot 验证首次安装、依赖补装、配置保留和重复安装。24.10.8 本机下载器访问软件源受限，使用按官方索引校验的本地镜像。25.12.7 直接用官方软件源。chroot 没有启动整套固件，不能替代各机型的开机测试。

### 核心与迁移

- 2026-12-26 查询 [npm dist-tags](https://registry.npmjs.org/-/package/openclaw/dist-tags)，长期通道为 `2026.11.35`，最新通道为 `2026.12.21`。核对两个 npm 包的 SHA512、清单、Node.js 版本范围和白名单脚本。安装时跳过未审核的 npm lifecycle。
- Kwrt 上使用独立的服务用户工作目录、临时目录和回环端口，分别运行 Node.js 24.24.0 与两个核心。实测初始化、配置校验、诊断、微信 2.4.10 加载、Gateway 启动和健康检查。测试配置从 `2026.9.36` 分别迁到两个通道，并从 `2026.11.35` 迁到 `2026.12.21`，核对端口、绑定方式、认证及微信启用状态。长期通道隔离恢复后再次启动成功。
- macOS arm64 上对每个新核心分别用占位凭据跑 38 种 API Key 方式，核对认证库、区域地址和默认模型。Vercel 只写入凭据，另行设定模型后验证通过。另测每版 6 种自定义接口和本地模拟的 Ollama 服务。动态列表在离线时可以为空，账号权限和上游服务可用性需由实际账号验证。
- 诊断命令能运行不等于所有检查通过。新核心的隔离环境存在诊断提示，Kwrt 上未验证需要 systemd 的代理进程隔离能力。未实际发送模型推理请求，未验证 OAuth 授权、微信扫码和消息收发。

### 存储与内存

在同一台 Kwrt 机器上，使用同一个 `2026.11.35` tarball 比较预检步骤。文件占用取 `du -sk`，校验进程峰值取 Node.js `process.resourceUsage().maxRSS`。两次完整性检查都通过，清单和两份脚本逐字节相同。

| 项目 | 优化前 | 优化后 |
| --- | ---: | ---: |
| 预检解压目录 | 364,884 KiB | 192 KiB |
| SHA512 校验进程峰值 | 173,668 KiB | 54,952 KiB |

这些数字仅反映安装预检。长期通道候选核心及其依赖实占约 627 MiB，临时 npm 缓存约 309 MiB。实机安装分区检查时只剩 307 MiB，已验证空间检查会拦下升级。实际网关仍运行原有核心，未在该分区执行新核心原地替换，未验证故障断电恢复。

## 维护者复查入口

```sh
sh tests/run_all.sh
sh scripts/build_ipk.sh dist
```

测试覆盖安装器、路径与权限、运行时清单、网关与 PTY 进程识别、UCI 同步、模型和微信、备份恢复、诊断、升级锁与回滚。建议在设备上另行检查下列只读命令。提供故障反馈时请隐去私有路径、账号和凭据。

```sh
/etc/init.d/openclaw check_exec
/etc/init.d/openclaw status_service
openclaw-env versions --offline
```

相关上游实现包括 [opkg 本地包查询](https://github.com/openwrt/opkg-lede/blob/80503d94e356476250adaf1f669ee955ec26de76/libopkg/opkg_cmd.c)、[apk info](https://github.com/alpinelinux/apk-tools/blob/84f46aecf4100b943c55eeab327da9ba28aff1d1/src/app_info.c)、[procd 实例启动及更新](https://github.com/openwrt/procd/blob/e9c33ebee813ec41021537ec912969db541d8665/service/instance.c)、[OpenClaw 插件安装来源](https://github.com/openclaw/openclaw/blob/v2026.11.35/src/plugins/install-source-plan.ts)和 [Node.js 24.24.0 发布说明](https://nodejs.org/en/blog/release/v24.24.0)。终端的跨窗口通信和 URL 处理参考 [MDN postMessage](https://developer.mozilla.org/en-US/docs/Web/API/Window/postMessage) 与 [URI 片段](https://developer.mozilla.org/en-US/docs/Web/URI/Reference/Fragment)。
