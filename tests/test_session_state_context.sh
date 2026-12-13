#!/bin/bash
# hooks/session-state.sh — context fields across restarts

sandbox_home

WORK_DIR=$(mktemp -d)
TRANSCRIPT="$WORK_DIR/transcript.jsonl"
printf '{}\n' > "$TRANSCRIPT"

ctx_start() {
  jq -nc --arg src "$1" --arg sid "$2" --arg tr "$TRANSCRIPT" \
    '{source:$src, session_id:$sid, transcript_path:$tr}' \
    | bash "$PLUGIN_DIR/hooks/session-state.sh" >/dev/null 2>&1
}
ctx_seed2() {
  printf '{"session_id":"%s","started":1000,"restarts":1,"context_used_pct":47,"context_window_size":200000,"context_at":1700000000,"context_told":1}' \
    "$1" > "$TOPIC_STATE_DIR/$1.json"
}

for src in resume startup; do
  ctx_seed2 "k$src"
  ctx_start "$src" "k$src"
  sf="$TOPIC_STATE_DIR/k$src.json"
  assert_eq "$src keeps the share"       "$(jq -r '.context_used_pct' "$sf")" "47"
  assert_eq "$src keeps the window size" "$(jq -r '.context_window_size' "$sf")" "200000"
  assert_eq "$src keeps the timestamp"   "$(jq -r '.context_at' "$sf")" "1700000000"
  assert_eq "$src keeps the told mark"   "$(jq -r '.context_told' "$sf")" "1"
done

for src in clear compact; do
  ctx_seed2 "r$src"
  ctx_start "$src" "r$src"
  sf="$TOPIC_STATE_DIR/r$src.json"
  assert_eq "$src resets the told mark"  "$(jq -r '.context_told' "$sf")" "0"
  assert_eq "$src drops the old share"   "$(jq -r '.context_used_pct' "$sf")" "null"
  assert_eq "$src drops the timestamp"   "$(jq -r '.context_at' "$sf")" "null"
done

# a file from before this feature gets a clean told mark
printf '{"session_id":"old","started":1000,"restarts":0}' > "$TOPIC_STATE_DIR/old.json"
ctx_start resume old
assert_eq "old file: told mark is 0"   "$(jq -r '.context_told' "$TOPIC_STATE_DIR/old.json")" "0"
assert_eq "old file: no share invented" "$(jq -r '.context_used_pct' "$TOPIC_STATE_DIR/old.json")" "null"

sandbox_cleanup
