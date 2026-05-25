#!/usr/bin/env bash
# Phase 2: 全自动循环
# 仅当回归测试可以通过 CLI 跑（npm test / Playwright / Cypress 等）时使用。
# 用 `codex exec` 在 CLI 里跑测试并写 JSON，不依赖 Codex Computer Use 的 GUI 能力。
#
# 用法:
#   chmod +x scripts/agent-loop.sh
#   ./scripts/agent-loop.sh [max_rounds]

set -euo pipefail

MAX_ROUNDS="${1:-5}"
REPORT=".agent/reports/codex-report.json"
FIX_NOTE=".agent/reports/claude-fix.md"
CODEX_PROMPT=".agent/prompts/codex-tester.md"
CLAUDE_PROMPT=".agent/prompts/claude-fixer.md"

command -v jq     >/dev/null 2>&1 || { echo "❌ 需要 jq"; exit 1; }
command -v claude >/dev/null 2>&1 || { echo "❌ 需要 Claude Code CLI"; exit 1; }
command -v codex  >/dev/null 2>&1 || { echo "❌ 需要 Codex CLI: https://github.com/openai/codex"; exit 1; }

mkdir -p .agent/reports

for round in $(seq 1 "$MAX_ROUNDS"); do
  echo ""
  echo "===== Round $round / $MAX_ROUNDS · Codex 跑测试 ====="
  rm -f "$REPORT"

  codex exec -C . "$(cat "$CODEX_PROMPT")

当前轮次：$round
（注意：本轮在 Codex CLI 模式下运行，请直接用项目脚本/Playwright 执行回归，不要尝试 Computer Use）" \
    || { echo "⚠️  codex exec 非 0 退出，继续看 JSON"; }

  if [ ! -f "$REPORT" ] || ! jq empty "$REPORT" >/dev/null 2>&1; then
    echo "❌ Codex 没产出合法的 $REPORT，停止。"
    exit 1
  fi

  status="$(jq -r '.status // "blocked"' "$REPORT")"
  echo "📥 status=$status"

  case "$status" in
    pass)    echo "✅ 回归通过 (Round $round)"; exit 0 ;;
    blocked) echo "⛔ blocked，需要人工。"; exit 2 ;;
    fail)    : ;;
    *)       echo "❌ 未知 status=$status"; exit 1 ;;
  esac

  echo "===== Round $round / $MAX_ROUNDS · Claude 修复 ====="
  rm -f "$FIX_NOTE"

  claude -p "$(cat "$CLAUDE_PROMPT")

当前轮次：$round" \
    --output-format json \
    --allowedTools "Read,Edit,Write,Bash(npm *),Bash(pnpm *),Bash(yarn *),Bash(npx *),Bash(git diff*),Bash(git status*)" \
    > ".agent/reports/claude-round-${round}.json"

  if ! tail -n 5 "$FIX_NOTE" 2>/dev/null | grep -q '^\[FIX_DONE\]$'; then
    echo "⚠️  Claude 没输出 [FIX_DONE]，停止避免无限循环。"
    exit 1
  fi
done

echo "❌ 达到最大轮数 $MAX_ROUNDS 仍未通过。"
exit 1
