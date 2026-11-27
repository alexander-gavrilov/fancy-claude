#!/bin/bash
# UserPromptSubmit hook: tell the session, once, when its context share crosses
# a soft threshold, and once more at a hard threshold.
#
# The share is not in the hook input. The status bar script writes it into the
# session file (~/.claude/fancy-statusline/sessions/<session_id>.json) after each
# answer; this hook reads it. With no share on record the hook stays silent. In
# `claude -p` there is no status bar, so there is no share and nothing is said.
#
# The line goes out only as additionalContext of the submitted prompt. The mark
# `context_told` (0 none, 1 soft, 2 hard) keeps each threshold to one telling.
#
# Thresholds: FANCY_STATUSLINE_CONTEXT_SOFT (default 20) and
# FANCY_STATUSLINE_CONTEXT_HARD (default 50), in percent of the context window.
# Disable with FANCY_STATUSLINE_CONTEXT_NOTICE=off.

[ "${FANCY_STATUSLINE_CONTEXT_NOTICE:-}" = "off" ] && exit 0
# The topic summarizer runs `claude -p`, which fires this hook again.
[ -n "${FANCY_STATUSLINE_TOPIC_CHILD:-}" ] && exit 0

HOOK_DIR=$(cd "$(dirname "$0")" && pwd)
# shellcheck source=../lib/topic-lib.sh
. "$HOOK_DIR/../lib/topic-lib.sh" 2>/dev/null || exit 0

input=$(cat)
session_id=$(printf '%s' "$input" | jq -r '.session_id // empty' 2>/dev/null)
state_file=$(topic_state_path "$session_id") || exit 0
[ -f "$state_file" ] || exit 0

pct=$(jq -r 'if (.context_used_pct|type)=="number" then (.context_used_pct|floor) else empty end' \
  "$state_file" 2>/dev/null)
told=$(topic_state_read "$state_file" context_told 0)
case "$pct"  in ''|*[!0-9]*) exit 0 ;; esac
case "$told" in ''|*[!0-9]*) told=0 ;; esac

soft="${FANCY_STATUSLINE_CONTEXT_SOFT:-20}"
hard="${FANCY_STATUSLINE_CONTEXT_HARD:-50}"
case "$soft" in ''|*[!0-9]*) soft=20 ;; esac
case "$hard" in ''|*[!0-9]*) hard=50 ;; esac
[ "$soft" -ge "$hard" ] && { soft=20; hard=50; }

level=0
if   [ "$pct" -ge "$hard" ]; then level=2
elif [ "$pct" -ge "$soft" ]; then level=1
fi
[ "$level" -le "$told" ] && exit 0

if [ "$level" -eq 2 ]; then
  msg="Context notice: this session now uses ${pct}% of its context window. Wrap up soon: finish the current step, then tell the user a new session is needed and offer a short handover for it."
else
  msg="Context notice: this session now uses ${pct}% of its context window. At a good stopping point, tell the user this session is getting long and offer to continue in a new session."
fi

# Mark first: a lost mark would repeat the line, a lost line is only missed once.
topic_state_merge "$state_file" "$(jq -nc --argjson l "$level" '{context_told:$l}')" || exit 0

jq -nc --arg m "$msg" \
  '{hookSpecificOutput:{hookEventName:"UserPromptSubmit", additionalContext:$m}}'
