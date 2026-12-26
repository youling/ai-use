# 让另一台 Windows 电脑上的 Codex 安装 billion-context

适合已经用 **ChatGPT 账号**登录 Codex 的 Windows 桌面用户。一次安装覆盖同一用户、同一配置目录下使用内置 OpenAI 提供方的本地 Codex。无需 Magpie。云端任务、其他账号、其他电脑不会跟随改变。

## 复制给目标电脑上的 Agent

```text
请在当前 Windows 用户下安装 billion-context，允许写用户级 Codex 配置、安装隔离依赖、创建隐藏登录启动项，并用一条合成消息做真实请求验收。
从 https://github.com/youling/ai-use 获取指定提交（若未指定，先确认 main 已包含本指南），
核对 git rev-parse HEAD，读 AGENTS.md、agent-craft/CODEX_BILLION_CONTEXT.md，
审阅同一提交下 capabilities/codex-bili 的安装器和锁文件。先跑离线测试，再执行 install --probe。
默认直连。如我已指定可信的本机 HTTP 代理，使用 --upstream-port 指定端口。不要猜代理、切换账号、覆盖现有路由或强退桌面。
报告版本、备份路径、登录启动项、MCP 识别、真实请求与同会话用量、仍需重启验证的项目。省略密钥、会话原文和标识符。
```

如目标机需要代理，追加一句「这台电脑已启用可信的本机 HTTP 代理，端口为 10808」。仅在端口确实匹配时使用。安装器检查 TCP 连接，实际可达性由模型请求验证。

## Agent 执行步骤

1. 检查 `python` 为 Python 3.11+，同目录有 `pythonw.exe`，Node.js ≥20，npm 支持锁文件 v3，Git、Windows PowerShell 和可信 `codex.exe` 可用。运行 `codex.exe --no-daemon login status` 应为 ChatGPT。缺少前置条件时报告缺项，不从第三方镜像下载可执行文件。旧版不支持该选项时先核对客户端版本。
2. 在独立目录检出目标提交。已在该提交的仓库根目录时，直接执行下列 PowerShell 命令。第一次安装会联网获取锁定的 npm 包，`--probe` 还会使用账号额度。仅需本地检查时去掉 `--probe`。
3. 等当前工作保存后，**完全退出并重新打开 Codex 桌面版**。在新对话执行下节验收。不要让 Agent 在安装过程中结束承载它的桌面进程。

```powershell
Set-Location capabilities/codex-bili
python -I -B -m unittest discover -s . -v
if ($LASTEXITCODE -ne 0) { throw '离线测试失败' }
python -I -B bili.py install --probe
```

需要本机 HTTP 代理时，将最后一行换成 `python -I -B bili.py install --upstream-port 10808 --probe`。默认监听端口 8787 被占用时，先确认已有服务归属，再在首次安装时指定空闲端口，例如 `--port 18787`。重复执行相同参数会检查现有安装并按需启动。不会自动接管已有的 Bili、其他网关、自定义提供方或已选用的配置档案。

## 怎么证明生效

| 验收项 | 操作 | 通过依据 |
| --- | --- | --- |
| 服务与配置 | `python -I -B bili.py check` | 用户登录项、配置、仅本机监听的进程、健康响应及版本相符，Codex 回读的 MCP 命令和环境相符 |
| 真实模型请求 | `python -I -B bili.py probe` | 临时目录里的只读 Codex CLI 会话返回随机标记，Bili 对相同会话 ID 报告正数上下文用量 |
| 当前桌面对话 | 重开后发「请调用 Bili 的 acp_status，只报本会话状态和用量，先不要压缩。」 | 实际工具调用成功，能读到当前会话。只有 MCP 列表或「已优化对话」提示，证据不足 |
| 可逆压缩 | 在一次性测试对话中做下方练习 | 返回压缩块编号，完整恢复的原文包含预先记录的标记 |

**日常用法。** 在长任务里，让 Agent 先用 `acp_status` 看哪些旧材料已经处理完。需要找回细节时用 `search_context` 查摘要，再用 `decompress` 取原文。保留当前需求、权限边界、未决问题和正在编辑的代码。如果有 `acp_cache`，可查看缓存命中和折叠开销。

**压缩练习。** 在空白测试对话里分几轮生成一份较长的虚构日志，开头放一个随机标记，自己记下。继续几轮无关练习，等状态里出现可压缩范围，再发下面这段话。

```text
调用 acp_status，只选已经用完的虚构日志范围。若没有可压缩范围就报告未测试。
用 compress 压缩这段日志，摘要不含随机标记。记下返回的块编号。
用 search_context 定位该块，再用 decompress 完整恢复，回报原文里的随机标记和块编号。
```

短对话可能没有候选范围。不要为测试强压工作会话。手动压缩成功也不能保证任意长对话自动摘要成功。

## 安装器改了什么

- [安装器](../capabilities/codex-bili/bili.py)使用[上游项目](https://github.com/ranxianglei/billion-context/tree/v0.1.219)发布的 [npm 包 0.1.219](https://www.npmjs.com/package/billion-context/v/0.1.219)。以[提交的锁文件](../capabilities/codex-bili/package-lock.json)执行 `npm ci --ignore-scripts`，固定来源与完整性，禁用代理自动升级。没有全局替换 Node、npm 或 Codex。
- 安装目录为 `%LOCALAPPDATA%\ai-use\codex-bili\<安装编号>`，旁边的 `active.json` 指向生效版本。Windows 当前用户的 `HKCU\Software\Microsoft\Windows\CurrentVersion\Run` 下新增 `AiUseCodexBili`，用 `pythonw.exe` 在登录时检查配置并隐藏启动一次。没有常驻修复循环。若路由变化，不主动改回。
- 优先读取 `CODEX_HOME`，否则用 `%USERPROFILE%\.codex`。写入前把已有 `config.toml` 备份到同目录的 `config.toml.bak.bili-<随机编号>`。保留其他设置，添加顶层 `openai_base_url` 以及 `[mcp_servers.bili]` 和配套环境。MCP 运行包内 `dist/mcp.js`，`BILI_MCP_PROXY` 指向本机同端口。
- 桌面请求路径为 `Codex → localhost:8787/bili/https://chatgpt.com/backend-api/codex → 可选本机 HTTP 代理 → ChatGPT`。Bili 只绑定 IPv4 回环。请仅在可信的单用户环境使用，避免端口转发或共享。Bili 可以处理请求头、登录授权信息、对话和工具输出。关闭会话持久化（`BILI_PERSIST=0`）后仍有运行日志、配置备份和 Codex 自身历史。不要上传这些文件。
- [上游客户端说明](https://github.com/ranxianglei/billion-context/blob/v0.1.219/docs/clients.md)提供 `bili codex` 启动器和 `bili plugin install codex` 工具接入。前者只影响新启动的 CLI，后者单独使用时不转发模型请求。本教程的桌面接线由 ai-use 维护，组合了 [Codex 配置项](https://developers.openai.com/codex/config-reference/)和 [MCP](https://developers.openai.com/codex/mcp/)。客户端升级后请重新验收。其他系统可参考上游 CLI 路径，本安装器只支持 Windows。

## 排障与回滚

| 现象 | 处理 |
| --- | --- |
| 已安装但 `probe` 失败 | 安装仍保留。先 `check`，确认账号、直连或代理、客户端版本，再 `probe`。若影响日常使用，立即回滚 |
| 服务离线 | 在安装器目录执行 `python -I -B bili.py start`，再 `check`。检查 Windows 是否禁用了登录项、Node 路径是否变化、端口是否被占用 |
| 工具存在但报 `unknown plugin conversation` | 检查请求和 MCP 是否指向同一实例。代理刚重启时先发一轮新消息。若编辑过路由，重开桌面再查 |
| 开关其他网关后失效 | 对比备份和当前顶层地址。曾观察到 Magpie 断开 Codex 并改写配置后，Bili 服务仍在线、模型流量消失。[该版本的判断](https://github.com/yetone/magpie/blob/v0.1.7083/internal/agent/codex.go#L3405-L3409)按主机前缀与路径后缀匹配。使用 `localhost` 规避当时对 `127.0.0.1` 的误判，仍需检查后续版本 |
| 长对话 400 / 502 | 区分上游摘要拒绝、有效模型窗口和代理连通性。先保存关键结论与工作指针，缩小输入，必要时用 Codex 原生 `/compact` 或新会话接续。压缩无法扩大模型本身的窗口 |

### Codex 已经离线时，怎样自行恢复

保存工作。用安装时同一个 Windows 用户打开 **PowerShell**，若安装时自定义过 `CODEX_HOME`，先设回该目录。以下命令无需网络、模型或仓库副本。在安装器目录也可以直接运行 `python -I -B bili.py rollback`。

```powershell
$state = Join-Path $env:LOCALAPPDATA 'ai-use\codex-bili\active.json'
if (Test-Path -LiteralPath $state) {
    $installDir = (Get-Content -LiteralPath $state -Raw -Encoding UTF8 | ConvertFrom-Json).dir
    python -I -B (Join-Path $installDir 'bili.py') rollback
} else {
    Write-Output '没有待恢复记录。若仍离线，检查配置备份及当前路由。'
}
```

1. 脚本在安装依赖、启动服务和改配置前将进度写入 `active.json`。安装检查失败会尝试自动撤销，若断电或中途失败，重新运行上面的命令。不要手动删除进度文件。
2. 先从当前配置中撤销自己的地址和 MCP，保留同期无关编辑。配置写入受阻时先解除文件占用，再重试。若有人改过受管配置，请与备份逐项核对，保留其他设置，避免整份覆盖。
3. 接着移除自己的登录项，最后停止自己的进程。若某步失败，处理报错后再次回滚。每次重试都重新读取现状，即使备份只恢复了 MCP、没有恢复模型地址，也会单独清理受管 MCP。若你改过 MCP 内容，先比对备份，避免丢失自己的设置。
4. 归档前核对本次安装的模型路由、MCP、登录项和 Bili 进程都已解除。核验失败会保留恢复记录。其他程序接管端口或登录项时会保留对方。成功后完全重启 Codex 桌面，再决定是否重装。脚本保留安装目录、备份和已结束的记录。原来没有配置文件时可能留下空文件。

旧版安装成功且有记录时，请用新版仓库里的 `bili.py rollback` 处理。旧版安装失败且从未留下记录时，无法自动认领相关修改，应先对照配置备份检查。

### 复审时怎样重跑实测

在同一提交的 `capabilities/codex-bili` 目录执行 `python -I -B verify_live.py --real-request`，需要代理时追加 `--upstream-port` 和已确认的端口。该命令会下载锁定依赖并使用一次真实模型请求。它把配置、端口和注册表项放到测试位置，实际执行登录命令，在原账号上用临时 CLI 参数传入测试配置的接线，核对回复与同会话用量，再用另一个监听器占用原端口，验证回滚后仍可连接。仅在具备相应授权的 Windows 环境执行。[CI](../.github/workflows/codex-bili.yml) 只做离线测试，不用账号。实测记录见 [Issue #206](https://github.com/youling/ai-use/issues/206)。

## 已验证的边界

Windows 本地试验使用隔离的配置目录、独立端口和测试注册表路径。实测 npm 安装、Codex MCP 回读、重复安装、执行隐藏登录命令、真实 CLI 请求与同会话用量、回滚后原配置字节一致。真实请求通过临时参数指向测试实例，使用已有的 ChatGPT 登录。没有在测试中注销 Windows 或强退正在使用的桌面。另一次合成历史试验曾完整恢复 9,270 字节原文。新电脑仍须逐机核对桌面请求，成本和原生压缩的同任务对照见 [CRAFT-002](BACKLOG.md#craft-002上下文压缩与交互对照)。
