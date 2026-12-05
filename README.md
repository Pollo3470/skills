# Skills For Autonomous Engineering

[![skills.sh](https://skills.sh/b/Pollo3470/skills)](https://skills.sh/b/Pollo3470/skills)

面向 GitHub 仓库的编码 Agent skill 集合，可用于 Claude Code、Codex 等支持 [Agent Skills](https://agentskills.io/) 的工具。

本仓库与 [mattpocock/skills](https://github.com/mattpocock/skills) 配合使用：前者负责需求对齐、任务拆解与单任务实现，本仓库承接规划之后的批量无人值守交付、PR AI 审查收敛、模型路由与仓库日常维护。

## 解决的问题

### 1. 规划完成后仍需人工全程跟进

Spec、issue 与验收标准确定后，后续的分支编排、冲突处理、集成审查、QA 验收与合并往往仍需人工跟进；缺少决策边界时，Agent 要么在不该自行决断的地方擅自改动，要么为常规细节频繁打断维护者。

- [`afk-team-workflow`](skills/afk-team-workflow/SKILL.md)：以 team-lead 角色接手一批规划好的 Spec 子 issue 或零散 issue，拆分为最少且串行合入的 stage，将实现、集成审查、AI 审查收敛、QA 验收与修复分派给独立上下文的角色，并在 `.afk/` 中留存授权、裁决与交接记录。
- [`escalation`](skills/escalation/SKILL.md)：明确「自行决定、开 issue 或请示维护者」的判断顺序，仅在无法从现有事实推导且做错代价高的事项上暂停询问，并将待决事项整理为可直接确认推荐项的格式。
- [`afk-retrospective`](skills/afk-retrospective/SKILL.md)：批次结束后按需运行，对照最新默认分支核验遗留线索与返工原因，过滤低价值建议，生成离线 HTML 报告供维护者裁决。

### 2. AI 审查循环难以收敛

AI 审查机器人会对各种假设路径持续提出建议，执行者 Agent 若逐条采纳，每一轮改动都会引入新的审查范围，使 PR 越来越复杂。CodeRabbit、Codex、CodeQL 异步返回、限流与重启 CI，也会带来持续的等待与手工跟进。

- [`review-adjudication`](skills/review-adjudication/SKILL.md)：要求双向举证：采纳缺陷须给出触发路径与契约依据，驳回须指明既有不变量或非常规前提。每条发现归入本次修复、升级裁决、存量 follow-up 或驳回留痕，新问题当场修清，过度设计与过度防御直接驳回。
- [`pr-ai-review-loop`](skills/pr-ai-review-loop/SKILL.md)：接管审查机器人的轮询、等待、分批修复与线程回复，按 `docs/agents/review-bots.json` 只查询和等待已启用的机器人，直至当前 HEAD 满足审查覆盖、检查通过与安全门槛条件。

### 3. 单一模型配置难以兼顾成本、效率与审查质量

实际开发中常同时使用多个 AI 订阅或 API，不同模型也支持不同的推理强度（effort）。全部使用高配模型和高 effort 会拖慢简单改动并消耗过多额度；全部使用轻量模型则在复杂排障与架构设计上容易返工。同一模型和 Harness 兼任实现与审查，也容易漏掉同类问题。

- [`model-routing`](skills/model-routing/SKILL.md)：按任务类型分档配置执行模型与 effort，为方案与代码审查单独配置跨模型家族或跨 Harness 路由，并支持按 fallback 链降级。未配置时通过访谈结合 [Fei-Craft/real-api-pricing](https://github.com/Fei-Craft/real-api-pricing) 的单任务成本、月额度、effort 帕累托区间与任务契合度生成持久化配置。

### 4. 同类错误重复出现，仓库维护负担累积

同类工程错误会在多个 PR 中反复出现，而只增不减的文档与规范会逐渐过时，影响 Agent 对仓库规则的执行。同时，外部 issue 与 PR 中大量的复现、查重、按范围关闭与必需检查提醒，会持续占用维护时间。

- [`lessons`](skills/lessons/SKILL.md) 与 [`lessons-sweep`](skills/lessons-sweep/SKILL.md)：交付收尾时捕获值得改进环境的错误；定时巡检负责核验并计数，达到阈值后优先晋升为机械检查或精炼规范，同时清理已过时或已被检查替代的旧规则。
- [`triage-sweep`](skills/triage-sweep/SKILL.md)：定时分诊 issue 与外部 PR，自动关闭已实现或超范围请求、提醒补充信息或完成必需检查，并将长期无响应且价值已确认的外部 PR 转为 `ready-for-agent` issue，只把需要维护者决定的事项汇总到摘要。

## 安装与配置

### 1. 前置依赖

- 按 [mattpocock/skills 官方安装说明](https://github.com/mattpocock/skills#installation-30-second-setup)完整安装配套 skill，并在目标项目中运行一次 `/setup-matt-pocock-skills`。
- 本地安装 [`gh`](https://cli.github.com/)（已完成登录）、`jq` ≥ 1.7、`python3` 与 `bash`。

### 2. 安装 skill

整组安装到当前项目（各 skill 按名称协作，建议整组安装）：

```bash
npx skills@latest add Pollo3470/skills
```

按需指定 Agent、只装部分 skill 或更新：

```bash
npx skills@latest add Pollo3470/skills --skill '*' -a claude-code -a codex
npx skills@latest add Pollo3470/skills --skill escalation review-adjudication
npx skills@latest update
```

### 3. 首次运行与配置

无需提前手写配置文件：

- 测试命令、push 前检查、提交规范与 QA 核验方式等项目约定，继续留在仓库的 `AGENTS.md` 或 `CLAUDE.md` 中。
- 首次运行 `pr-ai-review-loop`、`lessons-sweep` 或 `triage-sweep` 时，skill 会扫描项目现状，在 `docs/agents/` 下生成对应配置文件。
- 首次使用 `model-routing` 时，skill 会通过访谈生成路由配置，默认写入 `~/.config/model-routing.json`（也可写入项目的 `docs/agents/model-routing.json` 覆盖）。

## Skill 目录

### 用户调用

配置了 `disable-model-invocation: true`，不占用 Agent 常驻上下文，按需手动调用或接入定时任务：

- [`afk-team-workflow`](skills/afk-team-workflow/SKILL.md)：将 Spec 子 issue 或一批零散 issue 经 stage PR 无人值守推进至合并。
- [`afk-retrospective`](skills/afk-retrospective/SKILL.md)：复盘已收尾的 AFK 批次，核验事实并生成改进报告。
- [`lessons-sweep`](skills/lessons-sweep/SKILL.md)：巡检合并记录，维护教训库，按阈值晋升检查或规范并清理过时规则。
- [`triage-sweep`](skills/triage-sweep/SKILL.md)：无人值守分诊 issue 与外部 PR，仅将待维护者决定的事项列入摘要。

### 模型调用

Agent 在条件命中时自动加载，其他 skill 也会按名称调用：

- [`escalation`](skills/escalation/SKILL.md)：判断事项应自行决定、创建 issue 还是请示维护者，并规范提问格式。
- [`review-adjudication`](skills/review-adjudication/SKILL.md)：通过双向举证将审查发现定性为本次修复、升级裁决、存量 follow-up 或驳回留痕。
- [`lessons`](skills/lessons/SKILL.md)：提 PR 前或收尾时自查值得改进环境的错误，按统一格式提交教训候选。
- [`model-routing`](skills/model-routing/SKILL.md)：按持久化配置选择执行模型、effort 与跨 Harness 审查路由；未配置时通过访谈生成配置。
- [`pr-ai-review-loop`](skills/pr-ai-review-loop/SKILL.md)：等待审查机器人、裁决发现、分级修复并推送，直至 PR 满足合并条件。

## License

[MIT](LICENSE)
