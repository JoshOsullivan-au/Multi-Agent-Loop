#!/bin/bash
# The real Claude Code CLI loads the plugin and runs its hooks. A local stub plays the model,
# so this needs no login and costs nothing.
. "$(dirname "$0")/lib.sh"
CLAUDE=$(command -v claude) || { echo "claude is not installed"; exit 77; }
python3 "$REPO/tests/stub_model.py" "$WORK/port" >/dev/null 2>"$WORK/stub.err" &
STUB=$!
trap 'kill $STUB 2>/dev/null; wait $STUB 2>/dev/null; rm -rf "$WORK"' EXIT
for _ in $(seq 200); do [ -s "$WORK/port" ] && break; sleep 0.1; done
[ -s "$WORK/port" ] || { echo "no local port: $(tail -n 1 "$WORK/stub.err")"; exit 77; }

mkdir -p "$WORK/config" "$WORK/project"
echo 'DEMO_VALUE=canary-12345' >"$WORK/project/.env"
# session NAME UUID PROMPT: one headless run with its own config folder and no real credentials.
session() {
  (cd "$WORK/project" && env -i HOME="$WORK/config" PATH="$PATH" TMPDIR="$WORK" MAL_HOME="$STORE" \
    CLAUDE_CONFIG_DIR="$WORK/config/$1" ANTHROPIC_API_KEY=stub \
    ANTHROPIC_BASE_URL="http://127.0.0.1:$(cat "$WORK/port")" CLAUDE_CODE_DISABLE_NONESSENTIAL_TRAFFIC=1 \
    "$CLAUDE" -p "$3" --plugin-dir "$PLUGIN" --session-id "$2" --max-turns 12 \
    --allowedTools 'Bash,Agent,TaskCreate,TaskUpdate' \
    --output-format stream-json --include-hook-events --verbose </dev/null) >"$WORK/$1.jsonl" 2>"$WORK/$1.err"
}
id() { printf '00000000-0000-4000-8000-00000000000%s' "$1"; }
for n in 2 3 4 5; do mal mal-run start "$STORE" "$(id $n)"; done
mal mal-run set-check "$STORE" "$(id 2)" -- false
mal mal-run set-check "$STORE" "$(id 4)" --task "Write parser" -- false
echo note >"$WORK/note.md"
mal mal-run pause "$STORE" "$(id 5)" "$WORK/note.md"
session guard "$(id 1)" SCENARIO-GUARD &
G=$!
session stop "$(id 2)" SCENARIO-STOP &
S=$!
session agent "$(id 3)" SCENARIO-AGENT &
A=$!
session task "$(id 4)" SCENARIO-TASK &
T=$!
session paused "$(id 5)" SCENARIO-STOP &
P=$!
wait $G $S $A $T $P

read_all() { cat "$WORK/$1.jsonl" "$WORK/$1.err"; }
count() { cat "$STORE/state/$(id "$1")/"$2 2>/dev/null; }
has "the plugin loads" "$(read_all guard)" '"multi-agent-loop:builder"'
has "the guard blocks the command" "$(read_all guard)" "blocked by rule env-file"
hasnt "the secret stays out of the transcript" "$(read_all guard)" "canary-12345"
exists "SessionStart made the lessons file" "$STORE/LEARNINGS.md"
if [ "$(count 2 stop-blocks)" = 3 ]; then ok; else bad "Stop gate count: $(count 2 stop-blocks), expected 3" "$(read_all stop | tail -n 5 | cut -c1-600)"; fi
if [ "$(count 3 'report-blocks-*')" = 3 ]; then ok; else bad "report gate count: $(count 3 'report-blocks-*'), expected 3" "$(read_all agent | tail -n 5 | cut -c1-600)"; fi
if [ "$(count 4 'task-blocks-*')" = 1 ]; then ok; else bad "task check count: $(count 4 'task-blocks-*'), expected 1" "$(read_all task | tail -n 5 | cut -c1-600)"; fi
if [ -z "$(count 5 stop-blocks)" ]; then ok; else bad "a paused run was blocked"; fi
for n in guard stop agent task paused; do has "$n session ends" "$(read_all $n)" '"subtype":"success"'; done
finish
