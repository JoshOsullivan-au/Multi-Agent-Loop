#!/bin/bash
# mal-run: start, set-check, pause, resume, status and end.
. "$(dirname "$0")/lib.sh"
S="$STORE/state/$SID"
today=$(date +%F)
seed_lessons

mal mal-run start "$STORE" "$SID"; is_rc "start" 0; exists "start writes the marker" "$S/run-marker"
mode=$(perl -e 'printf "%o", (stat shift)[2] & 07777' "$S/run-marker")
if [ "$mode" = 600 ]; then ok; else bad "marker mode is $mode, expected 600"; fi
mal mal-run start "$STORE" "$SID"; is_rc "a second start is refused" 1; has "second start names the way out" "$ERR" "--force"

mkdir -p "$WORK/a folder"
run /bin/bash -c 'cd "$1" && shift && /bin/bash "$@"' _ "$WORK/a folder" "$PLUGIN/bin/mal-run" set-check "$STORE" "$SID" -- bash -c 'pwd; exit 3'
is_rc "set-check" 0
run /bin/bash -c "$(cat "$S/done-check")"
is_rc "the saved check keeps its folder and quoting" 3; has "check folder" "$OUT" "a folder"
mal mal-run set-check "$STORE" "$SID" --task "Build the parser" -- "exit 4"; is_rc "task check" 0
has "task check saved by subject" "$(cat "$S/task-checks")" "Build the parser"
mal mal-run set-check "$STORE" "$SID" --task "Build the parser" -- "exit 5"
if [ "$(grep -c 'Build the parser' "$S/task-checks")" = 1 ]; then ok; else bad "a new task check replaces the old one"; fi
mal mal-run set-check "$STORE" other-session -- true; is_rc "set-check with no run" 1

mal mal-run pause "$STORE" "$SID"; is_rc "pause needs a note" 64
mal mal-run pause "$STORE" "$SID" "$WORK/missing.md"; is_rc "pause refuses a missing note" 1
echo "next: task 3" >"$WORK/note.md"
mal mal-run pause "$STORE" "$SID" "$WORK/note.md"; is_rc "pause" 0
mal mal-run status "$STORE"; has "status shows the paused run" "$OUT" "paused"; has "status shows the note" "$OUT" "$WORK/note.md"
mal mal-run resume "$STORE" "$SID"; is_rc "resume in the same session" 0; absent "resume clears the pause" "$S/paused"
mal mal-run status "$STORE"; has "status shows the active run" "$OUT" "active"

mal mal-run pause "$STORE" "$SID" "$WORK/note.md"
mal mal-run resume "$STORE" session-2 --from "$SID"; is_rc "resume from another session" 0
exists "the run moved" "$STORE/state/session-2/run-marker"; exists "its check moved" "$STORE/state/session-2/done-check"
absent "the old marker is gone" "$S/run-marker"
mal mal-run resume "$STORE" session-3 --from nothing-here; is_rc "resume from an unknown run" 1

SID=session-2; S="$STORE/state/$SID"
mal mal-run end "$STORE" "$SID"; is_rc "end with no lesson" 1; exists "marker kept" "$S/run-marker"
mal mal-run end "$STORE" "$SID" --no-lessons "  "; is_rc "end with an empty reason" 1
add_lesson 001 2001-01-01
mal mal-run end "$STORE" "$SID"; is_rc "end with an old lesson" 1
printf '\n```\n### L-900 fenced\n- Seen: 1 (%s)\n```\n' "$today" >>"$STORE/LEARNINGS.md"
mal mal-run end "$STORE" "$SID"; is_rc "a lesson inside a fence does not count" 1
add_lesson 002 "$today"
mal mal-run end "$STORE" "$SID"; is_rc "end with a lesson of today" 0; absent "marker removed" "$S/run-marker"

mal mal-run start "$STORE" "$SID"
mal mal-run end "$STORE" "$SID"; is_rc "a lesson from before the start does not count" 1; has "reason" "$ERR" "has not changed"
mal mal-run end "$STORE" "$SID" --no-lessons "checked the log, nothing new"; is_rc "end with a reason" 0

mal mal-run start "$STORE" "../evil"; is_rc "bad session id" 64; absent "no path escape" "$STORE/evil"
mal mal-run start; is_rc "no arguments" 64
run /bin/bash "$PLUGIN/bin/mal-run" end "$STORE" never; is_rc "end with no run" 1
finish
