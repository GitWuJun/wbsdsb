# `codex-report.json` 数据契约

Codex → Claude 唯一的交接协议。Codex 写、Claude 读，**两端都不允许越过这个文件直接对话**。

## 字段表

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `round` | int (>=1) | ✅ | 当前是第几轮回归 |
| `timestamp` | ISO8601 string | ✅ | Codex 写入时间 |
| `status` | enum | ✅ | `pass` / `fail` / `blocked` |
| `summary` | string (<=140字) | ✅ | 一句话总结 |
| `issues` | array | ✅ | `status=pass` 时为 `[]` |
| `next_action` | enum | ✅ | `pass` / `fix_required` / `need_human` |

## issue 子结构

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `id` | string | ✅ | 形如 `UI-001`，三位数字递增 |
| `severity` | enum | ✅ | `blocker` / `major` / `minor` |
| `page` | string | ✅ | 出问题的页面路径或名称 |
| `repro_steps` | string[] | ✅ | 复现步骤，至少 1 条 |
| `expected` | string | ✅ | 期望表现 |
| `actual` | string | ✅ | 实际表现 |
| `evidence` | string | ⛔ ≤4KB | 核心日志/栈，**不要贴整页 HTML 或 base64** |
| `screenshot_paths` | string[] | 可选 | 截图相对路径 |
| `suspected_area` | string | 可选 | 可能相关的文件 / 模块 |

## 状态机

```
status=pass     → next_action=pass         → Claude 不被调用，流程结束
status=fail     → next_action=fix_required → Claude 被自动调用修复
status=blocked  → next_action=need_human   → 流程暂停，等人工处理
```

## 示例（`status=fail`）

```json
{
  "round": 2,
  "timestamp": "2026-05-25T10:32:11Z",
  "status": "fail",
  "summary": "登录后跳转失败，控制台 401",
  "issues": [
    {
      "id": "UI-001",
      "severity": "blocker",
      "page": "/login",
      "repro_steps": [
        "打开 http://localhost:5173/login",
        "输入测试账号 admin / admin123",
        "点击 [登录] 按钮"
      ],
      "expected": "跳转到 /dashboard 并显示欢迎语",
      "actual": "停留在 /login，控制台 POST /api/auth 返回 401",
      "evidence": "Console:\nPOST http://localhost:5173/api/auth 401 (Unauthorized)\nResponse: {\"error\":\"invalid token format\"}",
      "screenshot_paths": [".agent/reports/screenshots/round-2/login-fail.png"],
      "suspected_area": "src/api/client.ts 的 Authorization header 拼接"
    }
  ],
  "next_action": "fix_required"
}
```

## 示例（`status=pass`）

```json
{
  "round": 3,
  "timestamp": "2026-05-25T10:45:02Z",
  "status": "pass",
  "summary": "所有核心路径通过",
  "issues": [],
  "next_action": "pass"
}
```
