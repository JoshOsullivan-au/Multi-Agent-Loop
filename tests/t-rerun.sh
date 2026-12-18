#!/bin/bash
# mal-rerun, mal-verify-template, mal-log and mal-roles.
. "$(dirname "$0")/lib.sh"
mal mal-rerun -- sh -c 'echo hi; exit 5'; is_rc "exit code passes through" 5; has "prints the code" "$OUT" "exit=5"
mal mal-rerun --claim 0 -- false; is_rc "claim" 1; has "mismatch" "$OUT" "MISMATCH claim=0 actual=1"
mal mal-rerun --claim 0 -- true; has "match" "$OUT" "MATCH claim=0 actual=0"
mal mal-rerun --claim x -- true; is_rc "bad claim" 64
mal mal-rerun --red "$STORE" "$SID" -- false; is_rc "red" 0; has "red ok" "$OUT" "RED ok"
mal mal-rerun --red "$STORE" "$SID" -- true; is_rc "a check that passes on unfixed code" 1; has "missing" "$OUT" "RED MISSING"
mal mal-rerun --red "$STORE" "$SID" -- no-such-command-here; is_rc "a check that never ran" 1; has "invalid" "$OUT" "RED INVALID"
if [ "$(wc -l <"$STORE/state/$SID/red.log")" -eq 3 ]; then ok; else bad "red.log does not hold every run"; fi

mal mal-verify-template demo; is_rc "template" 0; printf '%s\n' "$OUT" >"$WORK/v.sh"
run /bin/bash -n "$WORK/v.sh"; is_rc "template parses" 0
run /bin/bash "$WORK/v.sh"; is_rc "an empty done check is not a pass" 1
sed 's/^# Checks go here\./pass "1 x" y/' "$WORK/v.sh" >"$WORK/v2.sh"; run /bin/bash "$WORK/v2.sh"; is_rc "one pass" 0
sed 's/^# Checks go here\./pass "1 x" y; skip "2 z" "no tool"/' "$WORK/v.sh" >"$WORK/v3.sh"; run /bin/bash "$WORK/v3.sh"; is_rc "a skip is not a pass" 1
mal mal-verify-template '../x'; is_rc "bad name" 64

L="$STORE/state/$SID/decisions.tsv"
mal mal-log add "$STORE" "$SID" split "three tasks" "no shared files" "git ls-files" open; is_rc "log" 0
mal mal-log add "$STORE" "$SID" fix $'tab\there' $'line\nbreak' '=SUM(A1)' "done"; is_rc "log odd text" 0
if [ "$(wc -l <"$L")" -eq 3 ]; then ok; else bad "each row is one line"; fi
if [ "$(awk -F'\t' '{print NF}' "$L" | sort -u)" = 6 ]; then ok; else bad "each row has six cells"; fi
has "formula cells are made safe" "$(cat "$L")" "'=SUM"
mal mal-log add "$STORE" "$SID" fix only-two; is_rc "missing cells" 64
mal mal-log audit "$STORE" "$SID"; is_rc "audit names open rows" 1; has "open row" "$OUT" "three tasks"
mal mal-log add "$STORE" "$SID" split "three tasks" "no shared files" "git ls-files" "done"
mal mal-log audit "$STORE" "$SID"; is_rc "a later row closes it" 0
mal mal-log add "$STORE" "$SID" fix "claimed" "because" "-" "done"
mal mal-log audit "$STORE" "$SID"; is_rc "audit names a row with no evidence" 1; has "row" "$OUT" "claimed"
mal mal-log audit "$STORE" nobody; is_rc "audit with no log is not a pass" 1

mal mal-roles "$STORE"; is_rc "roles" 0; has "builder default" "$OUT" "builder opus high default"; has "lookup default" "$OUT" "lookup haiku low default"
printf '# mine\nbuilder = sonnet xhigh\nbudget = small\n' >"$STORE/roles.conf"
mal mal-roles "$STORE"; has "file wins" "$OUT" "builder sonnet xhigh roles.conf"; has "budget steps effort down" "$OUT" "judge opus medium budget"; has "low stays low" "$OUT" "lookup haiku low"
printf 'budget = large\n' >"$STORE/roles.conf"; mal mal-roles "$STORE" builder; has "one role" "$OUT" "opus xhigh"
for line in 'builder = gpt high' 'builder = opus huge' 'chef = opus high' 'budget = vast' 'nonsense'; do
  printf '%s\n' "$line" >"$STORE/roles.conf"; mal mal-roles "$STORE"; is_rc "refuses: $line" 1; has "names the line" "$ERR" "line 1"
done
finish
