#!/bin/bash
# The lessons tools: mal-learn-check, mal-lessons-extract, mal-anneal-plan, mal-secret-scan.
. "$(dirname "$0")/lib.sh"
seed_lessons
add_lesson 001 2026-01-02 "Rerun every check" "verifier, testing"
add_lesson 002 2026-01-03 "Kill the group" "shell"
entry() { # entry RULE TAGS SEEN
  printf '### L-NNN A title\n- Status: active\n- Tags: %s\n- Seen: %s\n- Symptom: s\n- Cause: c\n- Rule: %s\n- Evidence: `exit=1`\n' "$2" "$3" "$1" >"$WORK/e.md"
}
mal mal-learn-check --read "$STORE" shell; has "read by tag" "$OUT" "L-002: Kill the group"; hasnt "other tags stay out" "$OUT" "L-001"
entry "Something new" "hooks" "1 (2026-02-01)"; mal mal-learn-check "$STORE" "$WORK/e.md"; is_rc "new entry" 0; has "next id" "$OUT" "### L-003 A title"
entry "rerun EVERY check." "testing, verifier" "1 (2026-02-01)"; mal mal-learn-check "$STORE" "$WORK/e.md"
has "duplicate" "$OUT" "DUPLICATE L-001"; has "raises Seen" "$OUT" "+ - Seen: 2 (2026-01-02, 2026-02-01)"
entry "x" "hooks" "1 (01/02/2026)"; mal mal-learn-check "$STORE" "$WORK/e.md"; is_rc "a date must be ISO" 1; has "says so" "$ERR" "YYYY-MM-DD"
entry "" "hooks" "1 (2026-02-01)"; mal mal-learn-check "$STORE" "$WORK/e.md"; is_rc "a missing rule" 1
K="sk-""ant-api03-$(printf "a%.0s" 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20 21 22 23 24)"
entry "use $K" "hooks" "1 (2026-02-01)"; mal mal-learn-check "$STORE" "$WORK/e.md"; is_rc "a secret in an entry" 1; hasnt "the secret is not repeated" "$OUT$ERR" "$K"

printf 'Lesson: do it. Evidence: exit=1\nLesson: no proof here\n' >"$WORK/r.md"
mal mal-lessons-extract "$WORK/r.md"; is_rc "extract" 1; has "kept" "$OUT" "Lesson: do it"; has "rejected" "$OUT" "REJECT Lesson: no proof here"
printf 'Lesson: key %s Evidence: x\n' "$K" >"$WORK/r.md"; mal mal-lessons-extract "$WORK/r.md"; hasnt "extract withholds a secret" "$OUT" "$K"

i=0
for s in "ghp_""aaaaaaaaaaaaaaaaaaaaaaaa" "github_pat_""11AAAAAAA0aaaaaaaaaaaa" "gho_""aaaaaaaaaaaaaaaaaaaaaaaa" "glpat-""aaaaaaaaaaaaaaaaaaaa" "AIza""SyAaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" "hvs.""aaaaaaaaaaaaaaaaaaaaaaaa" "-----BEGIN RSA PRIVATE"" KEY-----" "$K" "AKIA""ABCDEFGHIJKLMNOP" "npm""_aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa" "postgres://u:""pa55word@db/x" "password=""hunter2hunter2"; do
  i=$((i + 1)); echo "v $s" >"$WORK/s.txt"; mal mal-secret-scan "$WORK/s.txt"; is_rc "secret shape $i" 1; hasnt "shape $i is not printed" "$OUT" "$s"
done
echo "a token budget and a key idea" >"$WORK/s.txt"; mal mal-secret-scan "$WORK/s.txt"; is_rc "plain prose" 0
echo "handler secretsManagerGetSecretValueRequestHandlerXY broke; password: <yours>" >"$WORK/s.txt"; mal mal-secret-scan "$WORK/s.txt"; is_rc "a long name is not a secret" 0
mal mal-secret-scan "$WORK/none"; is_rc "an unreadable file is not clean" 2

mal mal-anneal-plan "$STORE"; is_rc "nothing to anneal" 0
add_lesson 003 2026-01-04 "Twice seen" "hooks" 2
mal mal-anneal-plan "$STORE"; is_rc "a plan" 4; has "promote" "$OUT" "promote L-003"
add_lesson 003 2026-01-05 "Same id" "hooks"; mal mal-anneal-plan "$STORE"; has "renumber" "$OUT" "renumber L-003"; has "to the next id" "$OUT" "L-004"
before=$(cksum <"$STORE/LEARNINGS.md"); mal mal-anneal-plan --backup "$STORE"; is_rc "backup" 0; exists "backup file" "$OUT"
if [ "$before" = "$(cksum <"$STORE/LEARNINGS.md")" ]; then ok; else bad "the plan changed the lessons file"; fi

# The seed passes its own checks.
cp "$PLUGIN/seed/LEARNINGS.md" "$STORE/LEARNINGS.md"
mal mal-anneal-plan "$STORE"; is_rc "the seed needs no annealing" 0
mal mal-learn-check --read "$STORE" verifier; has "the seed has verifier lessons" "$OUT" "L-"
finish
