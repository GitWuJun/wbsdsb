#!/usr/bin/env bash
# Phase 1: 半自动调度器
# - 你手动在 Codex app 启动 Computer Use（粘 .agent/prompts/codex-tester.md）
# - Codex 写完 .agent/reports/codex-report.json 后，本脚本检测到变化
# - 如果 status=fail，自动调 claude -p 修复
# - 修复完毕提示你"再去 Codex 跑一轮"
#
# 用法:
#   chmod +x scripts/watch-and-fix.sh
#   MAX_ROUNDS=5 ./scripts/watch-and-fix.sh

set -euo pipefail

REPORT=".agent/reports/codex-report.json"
FIX_NOTE=".agent/reports/claude-fix.md"
ROUND_FILE=".agent/reports/.round"
PROMPT_FILE=".agent/prompts/claude-fixer.md"
MAX_ROUNDS="${MAX_ROUNDS:-5}"

# ---- 前置检查 ----
command -v jq      >/dev/null 2>&1 || { echo "❌ 需要安装 jq"; exit 1; }
command -v claude  >/dev/null 2>&1 || { echo "❌ 需要安装 Claude Code CLI: https://docs.claude.com/en/docs/claude-code"; exit 1; }
[ -f "$PROMPT_FILE" ] || { echo "❌ 找不到 $PROMPT_FILE"; exit 1; }

mkdir -p "$(dirname "$REPORT")"
[ -f "$ROUND_FILE" ] || echo 0 > "$ROUND_FILE"

# 跨平台 mtime
get_mtime() {
  if [ ! -f "$1" ]; then return; fi
  stat -f %m "$1" 2>/dev/null || stat -c %Y "$1" 2>/dev/null
}

last_mtime="$(get_mtime "$REPORT" || true)"

cat <<EOF
👀 Watching $REPORT
   ▶ 现在请到 Codex app，把 .agent/prompts/codex-tester.md 的内容粘进对话框启动测试
   ▶ MAX_ROUNDS=$MAX_ROUNDS（超出会自动停下等人工）
   ▶ Ctrl+C 随时退出

EOF

while true; do
  cur="$(get_mtime "$REPORT" || true)"

  if [ -n "$cur" ] && [ "$cur" != "$last_mtime" ]; then
    last_mtime="$cur"
    sleep 1   # 等 Codex 把文件写完整

    if ! jq empty "$REPORT" >/dev/null 2>&1; then
      echo "⚠️  $REPORT 不是合法 JSON，等待下一次更新..."
      continue
    fi

    status="$(jq -r '.status // "blocked"' "$REPORT")"
    summary="$(jq -r '.summary // ""' "$REPORT")"
    issue_count="$(jq -r '.issues | length' "$REPORT")"

    echo ""
    echo "📥 收到 Codex 报告：status=$status, issues=$issue_count"
    echo "   $summary"

    case "$status" in
      pass)
        echo "✅ 回归通过，流程结束。"
        echo 0 > "$ROUND_FILE"
        exit 0
        ;;

      blocked)
        echo "⛔ Codex 报告 blocked，需要人工介入，停止自动修复。"
        exit 2
        ;;

      fail)
        round=$(( $(cat "$ROUND_FILE") + 1 ))
        echo "$round" > "$ROUND_FILE"

        if [ "$round" -gt "$MAX_ROUNDS" ]; then
          echo "❌ 超过最大轮数 $MAX_ROUNDS，停止。请人工介入或调高 MAX_ROUNDS。"
          exit 1
        fi

        echo ""
        echo "===== Round $round / $MAX_ROUNDS · Claude 修复 ====="

        # 删除旧的 fix note，避免误判 [FIX_DONE]
        rm -f "$FIX_NOTE"

        claude -p "$(cat "$PROMPT_FILE")

当前轮次：$round" \
          --output-format json \
          --allowedTools "Read,Edit,Write,Bash(npm *),Bash(pnpm *),Bash(yarn *),Bash(npx *),Bash(git diff*),Bash(git status*)" \
          > ".agent/reports/claude-round-${round}.json" \
          || { echo "⚠️  claude -p 退出非 0，保留 round 文件供排查"; }

        if [ -f "$FIX_NOTE" ] && tail -n 5 "$FIX_NOTE" | grep -q '^\[FIX_DONE\]$'; then
          echo "✅ Claude 完成修复 (Round $round)"
          echo "   ▶ 现在请到 Codex app，再粘一次提示词，末尾加：当前轮次：$((round+1))"
        else
          echo "⚠️  Claude 没有输出 [FIX_DONE]，请检查 $FIX_NOTE"
          echo "   不会自动进入下一轮，等你手动确认。"
        fi
        ;;

      *)
        echo "⚠️  未知 status=$status，跳过。"
        ;;
    esac
  fi

  sleep 2
done
