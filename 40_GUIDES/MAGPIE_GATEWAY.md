# Magpie AI 网关

Magpie 是 ai-use 可直接复用的 AI 网关。采用 Magpie 的部署，可以让 Human 和 Agent 使用同一套获准的模型入口，由网关管理多个供应商、模型和账号。具体接入按宿主和任务需要决定。 [Magpie 接入指南](https://usemagpie.ai/docs/start)

## 模型路由与账号池

- 同一供应商内，Magpie 可以按额度、轮换或会话粘性选择已启用的账号或 Key。跨供应商的模型可以组成路由组，按实际配置处理限流、额度耗尽与故障回退。 [路由组](https://usemagpie.ai/docs/routing-groups)
- Human 决定允许使用的账号、预算和数据范围。架构师与工头沿现有授权选子对话的模型和思考程度。Magpie 在获准的路线内执行请求。严格零元的任务要核对实际模型及整条回退链，Magpie 的 `Free first` 允许回退到付费模型。 [子对话与算力调度](../docs/AGENT_INTERFACE.md#112-子对话与算力调度) · [额度管理](https://usemagpie.ai/docs/quota)

## Library 与宿主发现

- 用 Library 向启用的客户端分发技能和按需触发提示。客户端仍按自身机制加载和执行，验收时用新会话分别核对分发、触发和实际工具结果。 [Magpie Library](https://usemagpie.ai/docs/library)
- Human Host 实例可在既有 HOST_AGENT.md 投影中提供网关入口、就绪探测、Library 来源和逻辑凭据引用。账号、模型与额度按需向实例查询。跨宿主调用按消费方配置受限 Gateway Key，由宿主保管上游登录。 [HOST_AGENT 模板](../50_TEMPLATES/HOST_AGENT_CONTRACT.md) · [远程网关](https://usemagpie.ai/docs/remote)

接入新客户端或宿主时，用授权的合成任务核对实际模型、思考档位、回退、用量和会话回执。原有 Work 入口负责授权、任务恢复和最终验收。 [10 月架构调研](../docs/research/agent-orchestration-2026-10-13/README.md#4-magpie真实能力重要缺口入厂位置) · [11 月 OpenCode 接线实测](../docs/research/magpie-cli-bridge-20261112/README.md)
