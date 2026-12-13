#!/bin/bash
# hooks/context-notice.sh — the one-time line about a growing context

sandbox_home
unset FANCY_STATUSLINE_CONTEXT_NOTICE FANCY_STATUSLINE_CONTEXT_SOFT FANCY_STATUSLINE_CONTEXT_HARD

ctx_seed() { # <sid> <pct> [told]
  jq -nc --arg sid "$1" --argjson p "$2" --argjson t "${3:-0}" \
    '{session_id:$sid, topic:"t", context_used_pct:$p, context_window_size:200000,
      context_at:1, context_told:$t}' > "$TOPIC_STATE_DIR/$1.json"
}
ctx_prompt() { # <sid>
  jq -nc --arg sid "$1" '{session_id:$sid, hook_event_name:"UserPromptSubmit", prompt:"hi"}' \
    | bash "$PLUGIN_DIR/hooks/context-notice.sh" 2>"$TEST_HOME/stderr"
}
ctx_text() { printf '%s' "$1" | jq -r '.hookSpecificOutput.additionalContext // empty' 2>/dev/null; }

# below the soft threshold: silent
ctx_seed below 19
out=$(ctx_prompt below)
assert_eq "below soft: no output" "$out" ""

# crossing the soft threshold: one line, as additionalContext of the prompt
ctx_seed soft 22
out=$(ctx_prompt soft)
assert_eq "soft: event name" "$(printf '%s' "$out" | jq -r '.hookSpecificOutput.hookEventName')" "UserPromptSubmit"
assert_contains "soft: line names the share" "$(ctx_text "$out")" "22%"
assert_eq "soft: exactly one line" "$(ctx_text "$out" | wc -l | tr -d ' ')" "1"
assert_eq "soft: no systemMessage" "$(printf '%s' "$out" | jq -r '.systemMessage // empty')" ""
assert_eq "soft: told mark is set" "$(jq -r '.context_told' "$TOPIC_STATE_DIR/soft.json")" "1"
assert_eq "soft: other fields survive" "$(jq -r '.topic' "$TOPIC_STATE_DIR/soft.json")" "t"

# second prompt at the same level: no repeat
out=$(ctx_prompt soft)
assert_eq "soft: second prompt is silent" "$out" ""

# growth inside the same level: still silent
ctx_seed grow 40 1
assert_eq "40% after soft told: silent" "$(ctx_prompt grow)" ""

# hard threshold: told again, firmer, once
ctx_seed hard 55 1
out=$(ctx_prompt hard)
assert_contains "hard: line names the share" "$(ctx_text "$out")" "55%"
assert_eq "hard: told mark is 2" "$(jq -r '.context_told' "$TOPIC_STATE_DIR/hard.json")" "2"
assert_eq "hard: second prompt is silent" "$(ctx_prompt hard)" ""
ctx_seed jump 60 0
out=$(ctx_prompt jump)
assert_eq "jump over both: one line" "$(ctx_text "$out" | wc -l | tr -d ' ')" "1"
assert_eq "jump over both: marked hard" "$(jq -r '.context_told' "$TOPIC_STATE_DIR/jump.json")" "2"

# thresholds from the environment
ctx_seed envs 8
out=$(FANCY_STATUSLINE_CONTEXT_SOFT=5 ctx_prompt envs)
assert_contains "custom soft threshold works" "$(ctx_text "$out")" "8%"
ctx_seed envh 30 1
out=$(FANCY_STATUSLINE_CONTEXT_HARD=25 ctx_prompt envh)
assert_contains "custom hard threshold works" "$(ctx_text "$out")" "30%"
ctx_seed envbad 25
out=$(FANCY_STATUSLINE_CONTEXT_SOFT=abc ctx_prompt envbad)
assert_contains "bad threshold falls back to 20" "$(ctx_text "$out")" "25%"

# off switch
ctx_seed off 60
out=$(FANCY_STATUSLINE_CONTEXT_NOTICE=off ctx_prompt off)
assert_eq "off switch: silent" "$out" ""
assert_eq "off switch: told mark untouched" "$(jq -r '.context_told' "$TOPIC_STATE_DIR/off.json")" "0"

# missing, broken, empty state: silent, no error
out=$(ctx_prompt nofile); rc=$?
assert_eq "missing file: silent" "$out" ""
assert_eq "missing file: exit 0" "$rc" "0"
assert_eq "missing file: no stderr" "$(cat "$TEST_HOME/stderr")" ""
printf 'not json{' > "$TOPIC_STATE_DIR/broken.json"
out=$(ctx_prompt broken); rc=$?
assert_eq "broken file: silent" "$out" ""
assert_eq "broken file: exit 0" "$rc" "0"
assert_eq "broken file: no stderr" "$(cat "$TEST_HOME/stderr")" ""
printf '{"session_id":"nopct","topic":"t"}' > "$TOPIC_STATE_DIR/nopct.json"
assert_eq "no share recorded: silent" "$(ctx_prompt nopct)" ""
printf '{"context_used_pct":"lots"}' > "$TOPIC_STATE_DIR/junk.json"
assert_eq "non-numeric share: silent" "$(ctx_prompt junk)" ""
out=$(printf 'garbage' | bash "$PLUGIN_DIR/hooks/context-notice.sh" 2>&1); rc=$?
assert_eq "garbage input: silent, exit 0" "$out|$rc" "|0"
out=$(jq -nc '{session_id:"../x"}' | bash "$PLUGIN_DIR/hooks/context-notice.sh" 2>&1)
assert_eq "unsafe session id: silent" "$out" ""

# claude -p runs (the topic worker) must not get the line
ctx_seed child 60
out=$(FANCY_STATUSLINE_TOPIC_CHILD=1 ctx_prompt child)
assert_eq "summarizer child: silent" "$out" ""

sandbox_cleanup
