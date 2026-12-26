# ai-use

**让人和不同 AI 像一个可接力的工程团队一样合作：任务有边界、成果有证据、换模型或换人还能继续。**

这是一个公开的**人机协作工作手册**，提供角色分工、任务派发、阶段留痕、Review、恢复及按需阅读规则。你可以先用一个 AI 试验，不需要先安装舰队或搭建多 Agent 平台。**本仓的方法论不等于一键运行的托管服务。**

## 第一次来？先做一件小事

1. **挑一个你自己的项目**（已有 GitHub 仓库更方便），确定本次要解决的一个具体问题。
2. **把下面的提示词发给你常用的 AI**（例如 ChatGPT、Codex 或 OpenCode），让它先理解现状，不要立即动手。
3. **检查任务边界和验收是否准确**，再授权一项可验证的执行；让结果回到你自己的 Issue、分支、PR 或持久证据中。

```text
我想在自己的项目中试用 ai-use 协作方法。
工作手册：https://github.com/youling/ai-use
目标项目：<owner>/<project-repo>
这次的任务：<一个明确、可验证的问题>
本轮只授权只读分析和方案，不允许直接改代码或执行外部操作。

请先定位当前治理仓；准备执行角色时，首先读取现行 AGENTS.md（L0），
然后按需读取目标项目规则和当前任务，不要通读整个手册。
请说明实际读到的资料、任务边界、验收方法与下一步。
如果无法访问 GitHub，请明确说出，不要冒充已核验或已写回。
```

**详细教程：** [从零开始使用 ai-use（五分钟试用、长期多 Agent、完整工作空间）](docs/GETTING_STARTED.md)。

**已经在做多 Agent 项目？** 参看 [角色与职责](20_ROLES/README.md)、[派单示例](50_TEMPLATES/DISPATCH_PAIR.md) 与 [执行接口](docs/AGENT_INTERFACE.md)，按项目实际规模使用，不必为简单任务搭一整套治理层级。

**给正在执行/恢复任务的 Agent：** 当前治理仓 [`AGENTS.md`](AGENTS.md) 是第一份规范性读取（BOOT-1 只允许先寻址）；[START_HERE](START_HERE.md) / [Reading Map](READING_MAP.md) 是**规则导航**，不是面向新人的逐步教程。仅加载本次任务需要的规则与项目事实。

[路由总览](docs/ROUTING_INDEX.md) · [规则路由目录源](ROUTING_CATALOG.yaml) · [人机协作工艺](agent-craft/README.md)

**Windows 工具** · [为 Codex 安装、验证和回滚 billion-context](agent-craft/CODEX_BILLION_CONTEXT.md) · [WinX-PS7 更新 PowerShell 7 并切换 Win+X 入口（未发布，查看验收进度）](agent-craft/BACKLOG.md#craft-004-winx-ps7)

---

## Architecture at a glance

```mermaid
flowchart TD
  H["Human\n目标 / 主权 / 风险"] --> G["ai-use Governance\nL0 + targeted L2"]
  G --> A["Global / Project Architect\n架构 / 授权 / Review"]
  G --> B["Bootstrap\nBOOT-1 / 2 / 3"]
  B -. "完成后定向收敛（非新门禁）" .-> I["Issue Topic Convergence\nGitHub Native §4.2 · 已生效"]
  A --> F["Foreman\n派单 / 协调 / 验收"]
  A -. "边界与阶段复盘" .-> E["软件工程 / 阶段图\nL2 方法 · 已接受"]
  F -. "现场恢复证据" .-> W["Worksite Log\n本地记录 · 不产生权限"]
  W -. "授权范围内对账回写" .-> D
  A -. "重大架构决策" .-> R["ARCH-0 / Prior Art\nArchitect 决策（非新角色）"]
  R -. "当前决策指针" .-> F
  F -->|"当前来源 / 未知项"| S["Subagent\nBUILD / INVESTIGATE / REPAIR / VERIFY"]
  S -->|"核对执行环境"| X["Execution Surfaces\nHost / Runner / Node / Container"]
  X -->|"结果 / 环境 / exact refs"| D["Git / GitHub\nWork / PR / Review / Evidence"]
  I -. "仅索引当前 Work" .-> D
  D -->|"回读与验收"| F
  D --> A
  G -. "公共可选参考实现" .-> AR["Agent Runtime\n源码 / 首次 candidate 已接受"]
  AR -. "可选执行环境" .-> X
  G -. "Human Host 规则" .-> HH["HOST_AGENT.md\n本地实例投影"]
  HH -. "就绪依据" .-> X
```

这张图是 **DERIVED navigation**：authority、角色、执行与 durable truth 的精确定义仍以对应 canonical 文档为准。复杂图/局部图按 [Diagram-as-Code](30_PROTOCOLS/DIAGRAM_AS_CODE.md) 下钻；Human 主控设备环境见 [Human Host Environment](30_PROTOCOLS/HUMAN_HOST_ENVIRONMENT.md)。

**L1 详情图：** [ai-use Project Detail Map 图源](docs/diagrams/project.architecture.json) · [图示维护契约](docs/diagrams/README.md) · [Research / 工厂经验索引](docs/research/README.md)（L3，按需阅读，非治理规则）。部署侧 Navigator 只消费/渲染这份 owner 图源，不复制第二份 ai-use 架构语义。

**治理规范已接受：** [冷启动后定向收敛](30_PROTOCOLS/GITHUB_NATIVE_FIRST.md)（[PR #185](https://github.com/youling/ai-use/pull/185)）、[产物定位与本地施工日志](30_PROTOCOLS/LOCAL_WORKSITE_LOG.md)（[PR #174](https://github.com/youling/ai-use/pull/174)）、[软件工程实践](30_PROTOCOLS/SOFTWARE_ARCHITECTURE_PRACTICE.md)与[阶段图示](30_PROTOCOLS/DIAGRAM_AS_CODE.md#31-阶段性进展图示与领域边界复盘)（[PR #178](https://github.com/youling/ai-use/pull/178)）均已合并。方法被采用不证明各项目已部署日志或完成架构改造。 [PR #190](https://github.com/youling/ai-use/pull/190) 另已将[末端研究分诊、Foreman 派单/父级验收与精确指针交接](docs/AGENT_INTERFACE.md#101-leaf-research-preflight--末端执行者的知识分诊与研究路线)、[执行上下文来源](30_PROTOCOLS/DURABLE_TRACE_PRINCIPLE.md#execution-context-provenance--执行上下文来源)纳入原有规范；确定且 current 的任务可以跳过外部检索。

**发行与候选分别看证据：** [Agent Runtime](agent-runtime/README.md) 的公共源码与首次 OCI candidate 已有[发行回执](https://github.com/youling/ai-use/issues/123#issuecomment-6044487814)和[验收关闭记录](https://github.com/youling/ai-use/issues/123#issuecomment-6247066989)；它仍是 candidate，未由此取得 stable、后续发行或 Host 部署验收。[通用 OCI Supply](capabilities/oci/README.md) 当前范围是 Tranche A 离线验证子集；后续构建、传输、接收与真实运行仍沿 [#181](https://github.com/youling/ai-use/issues/181) 分阶段验收；[Change-aware Work Graph](https://github.com/youling/ai-hub/issues/131) 的跨任务变更影响传播仍未实现。图是注明来源版本的导航快照，真实 PR/运行状态使用前必须回读当前 owner。


---

## Why

ai-use 从三个默认故障假设开始：

- **Human 不可靠**：记忆会衰减，注意力会切换，人会离开几天甚至忘记某条施工线；Human 不应成为消息总线、状态数据库或唯一调度时钟。
- **AI 不可靠**：上下文会丢、模型会漂移、Agent 会自述“完成”却缺少 durable evidence，也可能因为 token、provider、网络或会话中断突然消失。
- **执行环境不可靠**：电脑、节点、容器、网络、本地 workspace 和 provider runtime 都可能失效；任何单台设备都应当可丢弃、可替换。

因此，系统把 **Git/GitHub durable state** 作为协作授权与远端恢复基础；聊天是 working memory，本地[施工日志](30_PROTOCOLS/LOCAL_WORKSITE_LOG.md)保留尚未回写的现场证据，恢复后按当前权威来源对账。独有原件按 owner 的持久化规则保护，不把临时工作区或同机日志当作离机备份。

AI 很强，但如果只用聊天来驱动它写代码，长期工程会逐渐劣化：

- 聊天记忆会丢，人一走、会话一断，上下文就没了；
- 角色混乱：同一个 AI 既定义需求、又实现、又评审、又宣布"完成"；
- 无限 Review：为了"保险"不断加验证，却没人定义什么时候停；
- 上下文膨胀：每个 Agent 冷启动都要通读全部文档，成本随仓库线性增长；
- 自评完成：靠"我觉得没问题/生产级"收尾，而不是靠可验证证据；
- 多 Agent 相互污染：B 读 A 的结论，C 读 B 的结论，最后一起错。

ai-use 要解决的，不是"让 AI 写更多代码"，而是让 Human 与 AI 以一种**可恢复、可验证、成本与风险相称**的方式长期协作。

---

## Goal

ai-use 不追求让任何单个 Human、AI 或执行节点变得绝对可靠。它追求的是：

> **在参与者与执行环境都可能失败的前提下，让协作系统整体变得更可靠。**

这里的“更可靠”有明确含义：关键事实能够恢复，当前状态能够核验，权限边界能够判断，失败能够被观察，工作能够被其他合格参与者接管，最终结论能够追溯到 durable evidence。

因此，宪法不是某个 Architect 的个人习惯，而是所有参与者共享的协作边界。Human、Global/Project Architect、Foreman、Subagent、Runner 以及未来新增角色，都处在同一治理体系内。

但**治理覆盖所有参与者，不等于所有参与者都要通读全部治理文本**：

```text
GOVERNANCE_SCOPE = UNIVERSAL
CONTEXT_LOADING = ROLE_SCOPED + SCENE_TARGETED + PROGRESSIVE
```

每个参与者只加载当前角色与当前场景所需的最小充分规则：先获得稳定 Kernel，再根据 role、Work 与 scene 逐层展开；触发更深规则时再继续读取。宪法应当贯穿整个系统，而不是淹没每一个上下文。

这也要求宪法本身具有比普通项目文档更高的语义纪律：**少概念、硬边界、单一语义归属、最小重复、可判定优先。** 能用一个稳定不变量表达的，不写成多套近义规则；能放到下层协议的 mechanics，不塞进 Kernel；任何新增复杂度都必须证明它减少了更大的系统不确定性。

---

## Governance model

```
Human
  └─ Global Architect
       ├─ Project Architect A
       │     ├─ Foreman (Work 1)
       │     │    └─ Subagents (BUILD / INVESTIGATE / REPAIR / VERIFY)
       │     └─ Foreman (Work 2)
       ├─ Project Architect B
       │     └─ Foreman (Work 3)
       └─ ...
```

- **Human** 拥有最终主权：决定目标、优先级、接受标准、接受风险与重大治理方向，并可 override / revoke delegated authority。
- 普通 repository merge 可以按 current durable authority 委托给 Architect；production deploy、destructive / irreversible external action 的 authority 独立判断。
- **Human + Global Architect** 共同维护跨项目的"现行法"（宪法、阅读索引、跨项目边界、冲突裁决）。
- **Project Architect** 负责自己项目的架构自治，只背负本项目及必要跨仓契约的上下文。
- **Foreman（工头）** 对受托 Work / 有限阶段的执行闭环、子对话和 GitHub 回写负责，不另设“主工头”，也不取得 Architect 治理权。
- **Subagent** 是 Foreman 下有界执行上下文；BUILD / INVESTIGATE / REPAIR / VERIFY 属于模式。历史 Builder / Research / Repair / Verifier 标签按原 Work 保留，不再是新 Work 默认平级角色。详见 [Foreman Role Contract](20_ROLES/FOREMAN.md)。
- **Runner** 是确定性执行与安全工具，不是架构师，不是审批官。

这里描述的是**职责分层**，不是封建审批链：Project Architect 在自己项目内拥有日常架构自治，Global Architect 只在跨项目依赖、共享契约、治理冲突或资源优先级时才介入。

---

## Core ideas

- **Git/GitHub durable state** —— Work/权限与远端交付回到 Git/GitHub；本地现场补充恢复证据，唯一原件与未同步成果须先保全再清理。
- **evidence > self-report** —— 机器可验证证据（exact-head、tests、Git facts）强于自然语言自评。
- **minimum sufficient workflow** —— 治理强度与真实风险成比例，不做为治理而治理。
- **project-local truth** —— 项目事实留在项目仓，公共方法论不复制私有运行态。
- **layered reading** —— 文档存在于本仓 ≠ 每个 Agent 必读；冷启动成本与任务规模相关，不随文档总量线性增长。
- **independent workspace** —— 写任务使用物理隔离的可变工作区，不覆盖他人现场。
- **verification proportional to observed risk** —— 低风险可直接验收，普通高风险默认最多 1 个 fresh 独立验证上下文，多验证只在 Incident Mode；mode 标签不能替代独立性。
- **convergence > ceremony** —— 收敛优先于仪式完整。

---

## Read this repo

| 文件 | 给谁看 | 何时读 |
| --- | --- | --- |
| [新手使用指南](docs/GETTING_STARTED.md) | **第一次看到仓库的 Human** | 了解 ai-use 是什么，复制提示词试用一项任务，区分单 Agent / 多 Agent / 完整部署 |
| [`START_HERE.md`](START_HERE.md) | Human / Agent 的**规则导航** | 根据场景定位已有规则（由 Routing Catalog 生成，不是上手教程） |
| [`CONSTITUTION.md`](CONSTITUTION.md) | 全角色（尤其 Architect） | 治理冲突、重大裁决、理解体系时；普通任务不必通读 |
| [`READING_MAP.md`](READING_MAP.md) | 全角色（机器/人类导航） | L0 已加载后，需要知道当前角色/场景该 targeted 读什么时 |
| [`NAMESPACE.md`](NAMESPACE.md) | 全角色（zero-prompt 路由） | L0 后理解 `00→10→20→30→40→50→90` 的默认 next-hop chain；可 `SKIP` / `STOP_*`，不是 mandatory full-read order |
| [`AGENTS.md`](AGENTS.md) | 所有执行 Agent（机器 L0） | 每个执行/恢复/接管角色进入 normative rules 时首先读取 |
| [Architect Discovery 边界](20_ROLES/ARCHITECT_DISCOVERY.md) | 新领域/重大架构阶段的 Architect | Architecture Discovery 属于 Architect；按现有 [ARCH-0](docs/ARCHITECT_RECONNAISSANCE.md) 调研并裁决后再授权实施 |
| [Research & Factory Experience](docs/research/README.md) | Architect 定期更新技术图景或比较外部 Agent/provider 时 | 2026-11-17 治理/恢复技术综述，以及 Antigravity、ZCode、Magpie 等有限实证；全属 L3 evidence，不能代替 runtime/gate 验收 |
| [Foreman 角色合同](20_ROLES/FOREMAN.md) | 新派单 / 接任 Foreman | 对父级 Work 负责、安排子对话与 durable 回写时 targeted 阅读 |
| [本地施工日志](30_PROTOCOLS/LOCAL_WORKSITE_LOG.md) | 有长期现场、跨会话或重要非 GitHub 原件的工头 | 保存未回写事实、交接与恢复线索；短 GitHub-only 任务不强制建日志 |
| [软件工程实践](30_PROTOCOLS/SOFTWARE_ARCHITECTURE_PRACTICE.md) / [阶段图示](30_PROTOCOLS/DIAGRAM_AS_CODE.md#31-阶段性进展图示与领域边界复盘) | 处理实质领域/模块/接口变更的 Architect | 解释责任与变化边界，用当前图源和真实 delta 复盘；窄修复不强制绘图 |
| [`human/README.md`](human/README.md) | 二脑协作者 / Human | 跨 AI 记录 Human、日终提炼、上下文漂移后冷启动或切换协作者时 |
| [Recovery & Handoff](30_PROTOCOLS/RECOVERY_HANDOFF.md) | 需要恢复、交接或 context 判定的人 | 当前三分支 recovery 与 context contract；[旧 Session 路径](docs/SESSION_LIFECYCLE.md) 只保留兼容转向 |
| [`10_BOOT/BOOTSTRAP_CHECK_PROTOCOL.md`](10_BOOT/BOOTSTRAP_CHECK_PROTOCOL.md) | 所有执行 Agent | 启动状态验证（L2 按需） |
| [`10_BOOT/WORKSPACE_BOOTSTRAP_PROTOCOL.md`](10_BOOT/WORKSPACE_BOOTSTRAP_PROTOCOL.md) | 新组织 / Global Architect | 初始化 workspace、发现仓库角色、确认 Global Architect Ready（L2 按需） |
| [`30_PROTOCOLS/HUMAN_HOST_ENVIRONMENT.md`](30_PROTOCOLS/HUMAN_HOST_ENVIRONMENT.md) | Human Host 上的 Agent | 新机 bootstrap、目录/工具/cache/state 归整、Host drift/cleanup 时（L2 按需） |
| [`30_PROTOCOLS/DURABLE_TRACE_PRINCIPLE.md`](30_PROTOCOLS/DURABLE_TRACE_PRINCIPLE.md) | 所有执行 Agent | 需要留痕/返回 pointer 时（L2 按需） |
| [`00_KERNEL/LANGUAGE_POLICY.md`](00_KERNEL/LANGUAGE_POLICY.md) | 所有执行 Agent | 人类可见输出默认简体中文（L2 按需） |

一句话版：**人类第一次来先读[新手使用指南](docs/GETTING_STARTED.md)，Agent 执行/恢复/接管时先读当前 `AGENTS.md` L0。** 不要通读整个仓库；随后通过 [Routing Catalog](ROUTING_CATALOG.yaml) 的生成投影选路：`NAMESPACE.md` 展示 zero-prompt 下一跳，`READING_MAP.md` 展示当前层 `NEXT | SKIP | STOP_*` 与 targeted homes。`START_HERE.md` 是生成的规则导航，不是另一份执行规范。普通执行者通常只需要 L0 + 自己的精确任务 + 项目本地上下文。

---

**跨设备接续：** 架构师与工头先回读当前 Work 的目标、授权、验收、exact refs 和下一步；机器现场与未同步原件沿部署 owner 的[施工日志](30_PROTOCOLS/LOCAL_WORKSITE_LOG.md)恢复，再按 [Recovery & Handoff](30_PROTOCOLS/RECOVERY_HANDOFF.md) 对账。Agent 交接使用 Work 坐标、精确 durable 指针和下一动作，详细证据保留在原 owner 来源；聊天记录不单独承担恢复职责。

## governance repo vs control-plane role

| | governance repo（通常是 `ai-use` fork/clone） | `control_plane` role（仓库名由部署方自定） |
| --- | --- | --- |
| 性质 | 公开/可复用的方法论、治理体系、协作模式 | 部署实例自己的控制面 / runtime |
| 内容 | 原则、角色、模式、案例、rationale、阅读索引 | Work Order、项目路由、执行现场、安全核验、少量机器契约 |
| 定位 | 当前 governance repo 本身 | 由 `workspace_registry.control_plane.repo` 或等价 deployment registration 解析 |

`ai-hub` 只是一个常见的 control-plane 仓库命名示例，**不是公共 ai-use 指向上游维护者某个私有仓库的固定地址**。

ai-use **不负责**私有项目实时状态、active project topology、Runner runtime、本地 workspace 状态、私有 registry、当前谁在跑什么任务。这些属于部署实例自己的 `control_plane` role 或各项目仓。

本仓不保存具体私有项目的实时拓扑与状态，也不要求公共使用者读取任何上游维护者的私有控制面。

---

## 可复用的工程能力

- **[OCI Artifact Supply](capabilities/oci/README.md)**：面向业务与 Agent 的 OCI 制品合同与离线验证工具。当前公共子集核对单 manifest 的 OCI tar、可信期望 digest 和平台；实际构建、传输、接收仍由使用方现有授权工具承担。完整支持边界见 [能力合同](capabilities/oci/CONTRACT.md)。
- [Agent Runtime](agent-runtime/README.md)：Agent 专用的参考容器、conformance 与受控发布流程，可按自身验收复用通用 OCI 工具；业务容器保留自己的配方与运行验收。

---

## License

公共 Agent Runtime 产品线见 [agent-runtime](agent-runtime/README.md)：OpenCode
参考容器、Host exchange/credential contract、conformance 与受控 OCI 发布流程。

见 [`LICENSE`](LICENSE)。
