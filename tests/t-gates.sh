#!/bin/bash
# The Stop, TaskCompleted and SubagentStop gates and the SessionStart hook.
. "$(dirname "$0")/lib.sh"
S="$STORE/state/$SID"
today=$(date +%F)
seed_lessons
stop() { hook stop-gate.sh "$(json session_id="$SID" hook_event_name=Stop "$@")"; }
restart() { mal mal-run start "$STORE" "$SID" --force; }

# Outside a run every hook is silent and changes nothing.
stop; is_rc "stop outside a run" 0; empty "stop outside a run" "$OUT$ERR"
hook report-gate.sh "$(json session_id="$SID" agent_type=multi-agent-loop:builder last_assistant_message=done)"
is_rc "report outside a run" 0; empty "report outside a run" "$OUT$ERR"
hook task-check.sh "$(json session_id="$SID" task_id=1 task_subject=x)"; is_rc "task outside a run" 0
for h in stop-gate.sh report-gate.sh task-check.sh; do
  hook $h "not json"; is_rc "$h with bad input" 0
  hook $h ""; is_rc "$h with no input" 0
done

restart
stop; is_rc "a run with no done check blocks" 2; has "names set-check" "$ERR" "set-check"; has "names pause" "$ERR" "pause"
restart; mal mal-run set-check "$STORE" "$SID" -- "echo boom; exit 7"
stop; is_rc "a failing check blocks" 2; has "shows the exit code" "$ERR" "exit=7"; has "shows the output" "$ERR" "boom"
stop; is_rc "second block" 2
stop; is_rc "the third stop goes through" 0; has "and says to escalate" "$ERR" "human"
restart; exists "a new run keeps its marker" "$S/run-marker"; absent "a new run resets the counter" "$S/stop-blocks"

mal mal-run set-check "$STORE" "$SID" -- "exit 7"
stop 'background_tasks:=[{"id":"a","type":"subagent","status":"running"}]'
is_rc "waiting for a subagent is not a stop" 0; absent "and is not counted" "$S/stop-blocks"
stop 'background_tasks:=[{"id":"a","type":"workflow","status":"running"}]'; is_rc "waiting for a workflow" 0
stop 'session_crons:=[{"id":"c","recurring":false}]'; is_rc "waiting for a one-shot wakeup" 0
stop 'background_tasks:=[{"id":"a","type":"shell","status":"running"}]'; is_rc "a dev server does not switch the gate off" 2
stop 'background_tasks:=[{"id":"a","type":"subagent","status":"completed"}]'; is_rc "a finished subagent is not work in flight" 2

restart; mal mal-run set-check "$STORE" "$SID" -- "exit 7"
for state in failed killed; do
  stop "background_tasks:=[{\"id\":\"a\",\"type\":\"subagent\",\"status\":\"$state\"}]"; is_rc "a $state subagent is not work in flight" 2
done
hook stop-gate.sh "$(json session_id=../x)"; is_rc "an unsafe session id" 0
hook stop-gate.sh "[1]"; is_rc "input that is not an object" 0

restart; mal mal-run set-check "$STORE" "$SID" -- "exit 7"
echo note >"$WORK/n.md"; mal mal-run pause "$STORE" "$SID" "$WORK/n.md"; stop; is_rc "a paused run may stop" 0

restart; mal mal-run set-check "$STORE" "$SID" -- "true"
stop; is_rc "a green check with no lesson blocks" 2; has "asks for the lesson" "$ERR" "LEARNINGS.md"
add_lesson 001 "$today"; stop; is_rc "a green check with a lesson passes" 0

# The limit kills the whole process group.
restart; mal mal-run set-check "$STORE" "$SID" -- "sh -c 'echo \$\$ > \"$WORK/pid\"; sleep 30' & wait"
t0=$(date +%s)
hook stop-gate.sh "$(json session_id="$SID")" MAL_CHECK_LIMIT=2
is_rc "a hung check blocks" 2; has "names the limit" "$ERR" "2 s"
if [ $(($(date +%s) - t0)) -lt 12 ]; then ok; else bad "the limit did not hold"; fi
sleep 0.3
if kill -0 "$(cat "$WORK/pid")" 2>/dev/null; then bad "a child of the check survived"; else ok; fi
restart; mal mal-run set-check "$STORE" "$SID" -- "sleep 30 >/dev/null 2>&1 & echo \$! > '$WORK/pid2'; exit 1"
stop; sleep 0.3
if kill -0 "$(cat "$WORK/pid2")" 2>/dev/null; then bad "a background child outlived its check"; else ok; fi
restart; mal mal-run set-check "$STORE" "$SID" -- 'kill -TERM $$'
stop; has "a check ended by a signal" "$ERR" "exit=143"
# A counter that cannot be kept must not trap the session.
restart; mal mal-run set-check "$STORE" "$SID" -- "exit 1"; chmod 500 "$S"
stop; is_rc "no counter, no block" 0; has "and says so" "$ERR" "cannot count blocks"; chmod 700 "$S"
# A lock left by a killed hook is removed.
mkdir "$S/stop-blocks.lock"; touch -t 202001010000 "$S/stop-blocks.lock"
stop; is_rc "a stale lock does not switch the gate off" 2
restart; mal mal-run set-check "$STORE" "$SID" -- "sleep 4; exit 0"
hook stop-gate.sh "$(json session_id="$SID")" CLAUDE_PLUGIN_OPTION_CHECK_LIMIT_SECONDS=1
has "the limit comes from the plugin option" "$ERR" "1 s"

# TaskCompleted: only the check recorded for that task.
restart; mal mal-run set-check "$STORE" "$SID" -- "exit 1"
task() { hook task-check.sh "$(json session_id="$SID" hook_event_name=TaskCompleted "$@")"; }
task task_id=1 task_subject="Write docs"; is_rc "a task with no check of its own passes" 0
mal mal-run set-check "$STORE" "$SID" --task "Write parser" -- "echo nope; exit 2"
task task_id=2 task_subject="Write parser"; is_rc "a task with a failing check stays open" 2; has "output" "$ERR" "nope"
task task_id=9 task_subject="Write parser 2"; is_rc "the subject must match in full" 0
mal mal-run set-check "$STORE" "$SID" --task 7 -- "exit 3"
task task_id=7 task_subject="anything"; is_rc "a task id matches too" 2
task task_id=2 task_subject="Write parser"; task task_id=2 task_subject="Write parser"
task task_id=2 task_subject="Write parser"; is_rc "the fourth try goes through" 0; has "escalates" "$ERR" "human"
task task_id=7 task_subject="anything"; is_rc "each task has its own counter" 2

# SubagentStop: the report needs a result line.
restart
report() { hook report-gate.sh "$(json session_id="$SID" agent_id="${AID:-a1}" hook_event_name=SubagentStop "$@")"; }
report agent_type=multi-agent-loop:builder last_assistant_message="all good"; is_rc "no result line" 2; has "asks for it" "$ERR" "exit=<n>"
report agent_type=multi-agent-loop:builder last_assistant_message="all good, exit=0 I think"; is_rc "exit inside a sentence" 2
report agent_type=multi-agent-loop:builder last_assistant_message="no"; is_rc "third try goes through" 0
AID=a2
report agent_type=multi-agent-loop:builder last_assistant_message=$'done\nexit='; is_rc "exit needs a number" 2
report agent_type=multi-agent-loop:builder last_assistant_message=$'done\nexit=0 or so'; is_rc "the result has its own line" 2
AID=a4
report agent_type=multi-agent-loop:builder last_assistant_message=$'done\nexit=0'; is_rc "result line" 0
report agent_type=multi-agent-loop:reviewer last_assistant_message=$'could not run it\nblocked: no docker here'; is_rc "an honest blocked line" 0
report agent_type=multi-agent-loop:reviewer last_assistant_message=$'x\nblocked:'; is_rc "blocked needs a reason" 2
report agent_type=multi-agent-loop:lookup last_assistant_message="a.ts:3"; is_rc "lookup needs no result line" 0
report agent_type=other:builder last_assistant_message="x"; is_rc "other plugins are left alone" 0
printf '%s\n' '{"type":"assistant","message":{"content":[{"type":"tool_use","name":"SubagentHandback","input":{"message":"report\nexit=0"}}]}}' >"$WORK/t.jsonl"
AID=a3
report agent_type=multi-agent-loop:builder last_assistant_message="sent" agent_transcript_path="$WORK/t.jsonl"; is_rc "a report sent by SubagentHandback" 0
printf '%s\n' '{"type":"user","message":{"content":"exit=0"}}' >"$WORK/t2.jsonl"
report agent_type=multi-agent-loop:builder last_assistant_message="sent" agent_transcript_path="$WORK/t2.jsonl"; is_rc "other transcript text is not a report" 2

# SessionStart: seeds once, reports a run that is open, stays quiet otherwise.
rm -f "$STORE/LEARNINGS.md"
hook session-start.sh "$(json session_id=fresh source=startup cwd="$WORK")"; is_rc "session start" 0
exists "lessons file seeded" "$STORE/LEARNINGS.md"; empty "quiet with no run" "$OUT"
echo mine >"$STORE/LEARNINGS.md"; hook session-start.sh "$(json session_id=fresh source=startup cwd="$WORK")"
has "never overwrites the lessons file" "$(cat "$STORE/LEARNINGS.md")" "mine"
hook session-start.sh "$(json session_id="$SID" source=compact cwd="$WORK")"; has "reminds an active run after compaction" "$OUT" "active multi-agent-loop run"
(cd "$WORK" && /bin/bash "$PLUGIN/bin/mal-run" pause "$STORE" "$SID" "$WORK/n.md" >/dev/null)
hook session-start.sh "$(json session_id=fresh source=startup cwd="$WORK")"; has "offers a paused run of this folder" "$OUT" "--from $SID"
ln -s "$WORK" "$WORK/link"
hook session-start.sh "$(json session_id=fresh source=startup cwd="$WORK/link")"; has "also through a symlink" "$OUT" "--from $SID"
hook session-start.sh "$(json session_id=fresh source=startup cwd=/)"; empty "not in another folder" "$OUT"
finish
