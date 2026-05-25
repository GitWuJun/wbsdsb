# `.agent/` —— Claude Code × Codex 自动化协作目录

把"Claude 改代码、Codex 跑回归"这两件事用**文件交接**串起来，干掉手动复制粘贴。

## 角色分工

| 角色 | 工具 | 只能做 |
|---|---|---|
| 测试员 | Codex Computer Use | 跑回归，写 `reports/codex-report.json` |
| 修复者 | Claude Code CLI | 读 `reports/codex-report.json`，改代码，写 `reports/claude-fix.md` |
| 调度者 | `scripts/watch-and-fix.sh` 或 `scripts/agent-loop.sh` | 监听文件变化，触发下一步 |

**两端都不直接对话**，只通过 `reports/codex-report.json` 这一个文件交接。

## 目录

```
.agent/
├── README.md                       <- 你正在看的这份
├── prompts/
│   ├── codex-tester.md             <- 粘到 Codex 对话框里的固定提示词
│   └── claude-fixer.md             <- claude -p 自动喂给 Claude 的固定提示词
├── schema/
│   └── codex-report.contract.md    <- JSON 字段契约
└── reports/                        <- 运行时产物，不进 git
    ├── codex-report.json           <- Codex 写、Claude 读
    ├── claude-fix.md               <- Claude 写、人工读，末尾必有 [FIX_DONE]
    ├── claude-round-N.json         <- 每轮 claude -p 的结构化输出
    ├── .round                      <- 当前轮次计数
    └── screenshots/round-N/        <- Codex 的截图
```

## 三阶段使用方式

### Phase 1 · 半自动（Codex Computer Use 必须人手启动）

```bash
# 终端 1：监听 codex-report.json，一旦 status=fail 就自动调 Claude
./scripts/watch-and-fix.sh

# 终端 2（其实是 Codex app）：把 .agent/prompts/codex-tester.md 粘到 Codex 对话框
#   - 末尾加一行：当前轮次：1
#   - Codex 跑完，写 codex-report.json，对话框输出 REPORT_WRITTEN: fail
#   - watch-and-fix.sh 立刻调用 claude -p 修复
#   - 修复完毕，你看到 "现在请在 Codex app 里再跑一轮"
#   - 把同样的提示词重新粘一次，末尾改成"当前轮次：2"
```

把"复制粘贴一段长长的测试日志"砍成"粘一份固定提示词 + 改个数字"。

### Phase 2 · 全自动（要求测试可脚本化）

如果你的回归用 npm test / Playwright / Cypress 之类能 headless 跑的，直接用 Codex CLI：

```bash
./scripts/agent-loop.sh 5    # 最多 5 轮
```

`codex exec` 在 CLI 里跑测试 → 写 JSON → `claude -p` 修复 → 循环。**不需要 Computer Use**。

### Phase 3 · 沉淀

每次 Codex Computer Use 发现的问题，让 Claude 顺手补一条 Playwright 用例。
跑过的回归路径慢慢从 GUI 迁移到脚本，最终 Phase 1 的存在感会越来越低。

## 安全防线

- `MAX_ROUNDS` 默认 5，超出停下等人工
- `claude -p --allowedTools` 只放行 Read / Edit / Write 和常见包管理命令
- Claude **不被允许 commit**，所有改动留工作区，人工 review 后再提交
- `evidence` 字段强制 ≤ 4KB，避免 token 被长截图描述污染
- `[FIX_DONE]` sentinel 防止 Codex 在 Claude 还没写完时抢跑

## 常见误区

- ❌ "让 Codex Computer Use 当 MCP Server 被远程触发" —— 它是 macOS app 的 GUI 能力，没有这种 API
- ❌ "全自动跑一晚上" —— Computer Use 操作真实浏览器/App，没有 max rounds 极易失控
- ✅ "Computer Use 探索 → 沉淀为 Playwright → 用脚本循环跑" —— 这是真正能规模化的路径
