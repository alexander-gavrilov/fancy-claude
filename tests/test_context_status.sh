#!/bin/bash
# statusline-command.sh — writes the context share into the session file

sandbox_home
export CLAUDE_PLUGIN_ROOT="$PLUGIN_DIR"
unset FANCY_STATUSLINE_CONTEXT_NOTICE

ctx_render() {
  jq -nc --arg sid "$1" --argjson pct "$2" \
    '{session_id:$sid, cwd:"/tmp/proj", workspace:{project_dir:"/tmp/proj"},
      model:{id:"claude-opus-5", display_name:"Opus 5"},
      context_window:{context_window_size:200000, used_percentage:$pct, remaining_percentage:(100-$pct)}}' \
    | bash "$PLUGIN_DIR/statusline-command.sh" >/dev/null 2>&1
}

sf="$TOPIC_STATE_DIR/ctxstat.json"

ctx_render ctxstat 12
assert_eq "share is written"        "$(jq -r '.context_used_pct' "$sf")" "12"
assert_eq "window size is written"  "$(jq -r '.context_window_size' "$sf")" "200000"
case "$(jq -r '.context_at' "$sf")" in ''|null|*[!0-9]*) ok=bad ;; *) ok=ok ;; esac
assert_eq "timestamp is a number"   "$ok" "ok"

# unchanged share: the file is not touched
jq '.context_at = 5' "$sf" > "$sf.x" && mv "$sf.x" "$sf"
ctx_render ctxstat 12
assert_eq "unchanged share is not rewritten" "$(jq -r '.context_at' "$sf")" "5"

# changed share: rewritten, other fields kept
jq '.topic = "keep me"' "$sf" > "$sf.x" && mv "$sf.x" "$sf"
ctx_render ctxstat 31
assert_eq "changed share is rewritten" "$(jq -r '.context_used_pct' "$sf")" "31"
assert_eq "other fields survive"       "$(jq -r '.topic' "$sf")" "keep me"

# the told mark is not touched by the status bar
jq '.context_told = 1' "$sf" > "$sf.x" && mv "$sf.x" "$sf"
ctx_render ctxstat 33
assert_eq "told mark survives a write" "$(jq -r '.context_told' "$sf")" "1"

# off switch
rm -f "$TOPIC_STATE_DIR/ctxoff.json"
FANCY_STATUSLINE_CONTEXT_NOTICE=off ctx_render ctxoff 40
assert_file_missing "off switch: nothing written" "$TOPIC_STATE_DIR/ctxoff.json"

# bad session id: nothing written outside the directory
ctx_render '../evil' 40
assert_file_missing "unsafe session id writes nothing" "$HOME/.claude/fancy-statusline/evil.json"

# no context_window in the input: nothing written
jq -nc '{session_id:"ctxnone", cwd:"/tmp/proj", model:{id:"claude-opus-5"}}' \
  | bash "$PLUGIN_DIR/statusline-command.sh" >/dev/null 2>&1
assert_file_missing "no context numbers: nothing written" "$TOPIC_STATE_DIR/ctxnone.json"

sandbox_cleanup
