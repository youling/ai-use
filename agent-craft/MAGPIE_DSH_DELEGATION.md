# 用 Magpie 给 DSH 子智能体配置动态模型池

这个教程适合已经用 DeepSeek Harness（DSH）派工、希望给子智能体另选模型的团队。做法是授权一个固定的 Magpie 路由组，组内成员随目录更新。你也可以授权少量独立模型，让主对话在路由组和具体型号之间选择。

## 谁会用到

| 使用者 | 负责什么 | 什么时候用 |
| --- | --- | --- |
| 人类维护者 | 连接自己有权使用的账号，确定费用和数据范围，授权 DSH 可选的组和模型 | 第一次接入，或供应商、预算、项目权限发生变化 |
| 架构师、工头 | 读当轮授权，按验收标准选择模型或组及思考档位，并核验子任务结果 | 派发回归测试、证据核对、设计复核等可独立验收的子任务 |
| 验收者、接手人 | 对照派工参数、子对话请求、网关用量与最终产物 | 路由有变、出现限流、回答不完整，或接手长任务 |

本教程是可复验的本机配置方法。是否采用、向哪些提供方发送材料、能使用多少预算，沿用当前 Work 和对应 owner 的决定。 [Agent Interface](../docs/AGENT_INTERFACE.md) · [项目证据归属](../30_PROTOCOLS/OWNER_INSTANCE_BOUNDARY.md)

## 1. 先验收一条路线，再扩组

在 Magpie 连好提供方并核对精确模型 ID。下面用 WorkBuddy 的 HY4 Flash 举例。换成其他供应商时，按当前账户核对价格、额度、接口及回退。WorkBuddy 示例要求其插件已启用 **Free models only**，并且目录仍有这个零积分型号。 [Magpie 入门](https://usemagpie.ai/docs/start) · [WorkBuddy 插件的免费模型规则](https://github.com/magpie-community/plugins/blob/main/packages/workbuddy/README.md#free-models-only)

```bash
magpie models dsh
magpie model price workbuddy/hy4flash-free
magpie groups
magpie group add dsh-free-lab models=workbuddy/hy4flash-free routing=order stays=turn
magpie group show dsh-free-lab
```

选一个尚未使用的组名。安装版的 `group add` 会替换同名组。首轮用授权的合成文本测试，只放一个已核实的叶子模型，并核对提供方的回退设置。以下 Bash 例子使用本机网关和已在当前终端设置的授权变量；按自己的网关地址配置。 [网关请求格式](https://usemagpie.ai/docs/integrate)

```bash
route_test_session="dsh-route-test-$(date +%s)-$$"
curl --fail-with-body --no-buffer --max-time 45 \
  -H "Authorization: Bearer ${MAGPIE_GATEWAY_KEY:?Set your gateway key in this terminal}" \
  -H "Content-Type: application/json" \
  -H "X-Magpie-Session: ${route_test_session}" \
  --data-raw '{"model":"group/dsh-free-lab","messages":[{"role":"user","content":"Reply with exactly ROUTE_OK. No other text."}],"max_tokens":768,"stream":true}' \
  http://127.0.0.1:3425/v1/chat/completions
```

查看完整正文、正常结束事件以及 Magpie 用量中同一会话的请求模型、实际模型和费用。HTTP 200 之后还要核对正文和结束事件。费用需要按提供方回执核对，例如是否扣积分。 [Magpie 用量与价格来源](https://usemagpie.ai/docs/usage)

首条路线通过后，再加入经过核对的提供方匹配式。例如下面把 WorkBuddy 插件目录标为免费的模型和 OpenRouter 的具名免费变体纳入组。只包括你允许的提供方。以展开后的目录和账号可用性为准。 [路由组模式](https://usemagpie.ai/docs/start#routing-groups) · [Magpie 免费标记](https://usemagpie.ai/docs/free-models)

```bash
magpie group set dsh-free-lab 'models+=free:workbuddy/*,openrouter/*:free'
magpie group show dsh-free-lab
```

如果要纳入你在 Magpie 手动标记「对我免费」的提供方，用其实际 ID 添加 `provider-id/*` 匹配式。此标记表达你对该提供方的费用判断，网关用量仍按实际价格及账户回执记录。要求严格零费用的任务，核对执行、分类和全部回退路线的资格。变更某个提供方的手动标记时，同步维护组里的匹配式。 [手动免费标记的计价语义](https://github.com/yetone/magpie/blob/main/internal/provider/provider.go)

## 2. 在 DSH 授权固定组名

打开 DSH 的 **插件 → 子智能体 → 模型选择**，开启「允许 Agent 为子智能体选择模型」。在模型列表里找到 Magpie 分组并勾选 `group/dsh-free-lab`。也可勾选明确批准的独立模型，用于需要点名选模的任务。

用 **新建的 DSH 主会话** 测试授权。在已验证的 DSH 0.2.2‑rc.5 中，授权在新建主会话时记录，旧会话的子派工沿用旧授权。长程工作可以在可验收的交接点切换。之后只更新组内成员时，DSH 继续使用同一个已授权的组 ID。 [DSH 子模型授权设计](https://github.com/deepseek-ai/deepseek-harness/blob/master/.agents/notes/implemented/feature/2026-08-24-user-authorized-subagent-model-routes.md)

## 3. 主对话怎样派工

1. 用 `list_subagent_models` 查本会话的授权提供方，然后按提供方查模型。查精确型号时一并读支持的思考档位。Magpie 的适配器名称可能因接入协议而不同，以工具返回为准。
2. 按子任务的验收标准、工具需求和数据范围选择。已知步骤的回归、链接核查和固定格式整理可以从足够的低档或中档起步。鉴别未知故障、交叉证据冲突或权限边界时，结合具体难点升档。 [思考强度指南](../40_GUIDES/ADAPTIVE_REASONING_EFFORT.md)
3. 在调用中传模型和档位。例如下面假设会话授权提供方为 `magpie`，且该组列出 `medium`。若实际目录不同，用查询结果里的名字和档位替换。组入口的请求档位与执行模型最终收到的档位应分别核对。

```json
{
  "name": "route-smoke",
  "description": "核对低消耗组的实际派工",
  "prompt": "只处理以下合成样本。输入 A=2、B=3。只返回 SUM=5。",
  "provider": "magpie",
  "model": "group/dsh-free-lab",
  "reasoning_effort": "medium"
}
```

如果启用了 Magpie 的意图规则，路由组可以按任务文本决定模型和档位。先配置适合不确定任务的默认成员，再定义自动降档和升档规则。外部分类器会收到当前任务文本，数据许可要覆盖分类器。如果需要由架构师审查跨系统证据，再用显式模型指派阶段任务。 [Magpie 意图规则和分类输入](https://usemagpie.ai/docs/intent)

## 4. 验收与排查

| 现象 | 查看和处理 |
| --- | --- |
| 主对话只列出父模型 | 查是否为新建主会话，并确认子智能体设置已保存。用 `list_subagent_models` 重读授权 |
| 有组名却看不出实际选了谁 | 从子对话的 **轨迹 → 请求 → 选项** 读请求模型和档位。再查 Magpie 的路由或用量，确认实际提供方、叶子模型、档位和用量 |
| 组里新模型没出现 | 用 `magpie models dsh` 看客户端暴露，再用 `magpie group show dsh-free-lab` 看匹配式是否展开。检查型号下架或命名变化 |
| 网关返回 200，结果却不完整 | 检查正文、结束状态和用量。先判定是否已有输出或工具副作用，再决定重试、换路或接续 |
| 有手动免费标记，账单仍有数字 | 回读该请求的现金或积分计量。手动标记用于个人路由判断，当前账户回执用于验收 |

本机试点已验证组名到 HY4 Flash 的真实流式调用和零积分回执，也核对了 DSH 桌面授权、组成员的目录展开和既有会话的派工日志。新增授权后的首个真实桌面子任务还需要用上表逐项验收。 [现场试验回执](https://github.com/youling/ai-use/pull/200#issuecomment-7371545386)
