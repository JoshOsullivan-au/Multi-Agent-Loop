#!/bin/bash
# Runs every t-*.sh in parallel and prints one result line per file.
#   tests/run.sh [name ...]      for example: tests/run.sh guard gates
# Exit 0 only when at least one test ran and all passed. A SKIP is named in the summary.
# MAL_STRICT=1 (used in CI) turns a SKIP into a failure.
cd "$(dirname "$0")" || exit 2
OUTDIR=$(mktemp -d "${TMPDIR:-/tmp}/mal-run.XXXXXX") || exit 2
trap 'rm -rf "$OUTDIR"' EXIT
NAMES=("$@")
if [ ${#NAMES[@]} -eq 0 ]; then
  for f in t-*.sh; do n=${f#t-}; NAMES+=("${n%.sh}"); done
fi
for n in "${NAMES[@]}"; do
  (
    /bin/bash "t-$n.sh" >"$OUTDIR/$n.out" 2>&1
    echo $? >"$OUTDIR/$n.rc"
  ) &
done
wait
total=0 failed=0 skipped=0
for n in "${NAMES[@]}"; do
  total=$((total + 1))
  rc=$(cat "$OUTDIR/$n.rc" 2>/dev/null || echo 99)
  if [ "$rc" = 77 ] && [ "${MAL_STRICT:-0}" != 1 ]; then
    skipped=$((skipped + 1))
    printf 'SKIP %s: %s\n' "$n" "$(tail -n 1 "$OUTDIR/$n.out")"
  elif [ "$rc" = 0 ]; then
    printf 'PASS %s\n' "$(tail -n 1 "$OUTDIR/$n.out")"
  else
    failed=$((failed + 1))
    printf 'FAIL %s (exit %s)\n' "$n" "$rc"
    sed 's/^/  /' "$OUTDIR/$n.out"
  fi
done
printf 'files=%d failed=%d skipped=%d\n' "$total" "$failed" "$skipped"
[ "$total" -gt "$skipped" ] && [ "$failed" -eq 0 ]
