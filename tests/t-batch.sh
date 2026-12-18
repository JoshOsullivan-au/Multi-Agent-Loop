#!/bin/bash
# mal-batch: the pytest file, then the real command line (plan only, no network call to the API).
. "$(dirname "$0")/lib.sh"
command -v uv >/dev/null 2>&1 || { echo "uv is not installed"; exit 77; }
run uv run --no-project --quiet --python 3.12 --with 'anthropic>=2.22,<3' --with pytest pytest -q -p no:cacheprovider "$REPO/tests/test_mal_batch.py"
is_rc "pytest" 0; echo "$OUT" | tail -n 1
echo '{"custom_id":"a","params":{"model":"claude-haiku-5-5","max_tokens":10,"messages":[{"role":"user","content":"hi"}]}}' >"$WORK/r.jsonl"
mal mal-batch plan "$WORK/r.jsonl"; is_rc "plan on the command line" 0; has "counts the requests" "$OUT" "requests=1"
mal mal-batch submit "$WORK/r.jsonl"; is_rc "submit needs a cost limit" 64
finish
