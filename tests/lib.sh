# shellcheck shell=bash disable=SC2034
# Shared test helpers. Source this file from a t-*.sh test.
# Every test works in its own folder, whose name holds a space on purpose.
REPO=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
PLUGIN=${MAL_PLUGIN_ROOT:-$REPO/plugins/multi-agent-loop}
TMP=${TMPDIR:-/tmp}
WORK=$(mktemp -d "${TMP%/}/mal test.XXXXXX") || exit 2
STORE="$WORK/the store"
SID=session-1
PASSES=0
FAILS=0
trap 'rm -rf "$WORK"' EXIT
unset MAL_HOME MAL_CHECK_LIMIT CLAUDE_PLUGIN_DATA CLAUDE_PLUGIN_ROOT
unset CLAUDE_PLUGIN_OPTION_SECRET_GUARD CLAUDE_PLUGIN_OPTION_CHECK_LIMIT_SECONDS
mkdir -p "$STORE"
export CODEX_HOME="$WORK/codex home" # no test writes to the real Codex profile

ok() { PASSES=$((PASSES + 1)); }
bad() {
  FAILS=$((FAILS + 1))
  printf 'FAIL %s\n' "$1"
  [ -z "${2:-}" ] || printf '%s\n' "$2" | head -n 8 | cut -c1-600 | sed 's/^/     /'
}

# run CMD...: sets RC, OUT (stdout) and ERR (stderr).
run() {
  "$@" >"$WORK/.out" 2>"$WORK/.err" </dev/null
  RC=$?
  OUT=$(cat "$WORK/.out")
  ERR=$(cat "$WORK/.err")
}

# hook SCRIPT JSON [VAR=VALUE...]: runs a hook script the way Claude Code does.
hook() {
  local script=$1 json=$2
  shift 2
  local with=(/bin/bash)
  case "$script" in *.pl) with=(perl) ;; esac
  printf '%s' "$json" | env CLAUDE_PLUGIN_DATA="$STORE" CLAUDE_PLUGIN_ROOT="$PLUGIN" "$@" \
    "${with[@]}" "$PLUGIN/scripts/$script" >"$WORK/.out" 2>"$WORK/.err"
  RC=$?
  OUT=$(cat "$WORK/.out")
  ERR=$(cat "$WORK/.err")
}

# json KEY=VALUE...: prints a flat JSON object of strings. KEY:=VALUE inserts raw JSON.
json() {
  perl -MJSON::PP -e '
    my %h;
    for (@ARGV) {
      if (/^(\w+):=(.*)$/s) { $h{$1} = JSON::PP->new->allow_nonref->decode($2) }
      elsif (/^(\w+)=(.*)$/s) { $h{$1} = $2 }
    }
    print JSON::PP->new->canonical->encode(\%h);
  ' "$@"
}

is_rc() { if [ "$RC" = "$2" ]; then ok; else bad "$1: exit $RC, expected $2" "$OUT$ERR"; fi; }
has() { case "$2" in *"$3"*) ok ;; *) bad "$1: text not found: $3" "$2" ;; esac; }
hasnt() { case "$2" in *"$3"*) bad "$1: unexpected text: $3" "$2" ;; *) ok ;; esac; }
empty() { if [ -z "$2" ]; then ok; else bad "$1: expected no output" "$2"; fi; }
exists() { if [ -e "$2" ]; then ok; else bad "$1: missing $2"; fi; }
absent() { if [ -e "$2" ]; then bad "$1: still there: $2"; else ok; fi; }

mal() { local tool=$1; shift; run /bin/bash "$PLUGIN/bin/$tool" "$@"; }

seed_lessons() { printf '# Learnings\n\n## Entries\n' >"$STORE/LEARNINGS.md"; }
# add_lesson ID DATE [RULE] [TAGS] [SEEN]
add_lesson() {
  cat >>"$STORE/LEARNINGS.md" <<E

### L-$1 Title $1
- Status: active
- Tags: ${4:-verifier, testing}
- Seen: ${5:-1} ($2)
- Symptom: it broke.
- Cause: a cause.
- Rule: ${3:-rule number $1}
- Evidence: \`exit=1\`
E
}

finish() {
  printf '%s: %d passed, %d failed\n' "$(basename "$0" .sh)" "$PASSES" "$FAILS"
  [ "$PASSES" -gt 0 ] && [ "$FAILS" -eq 0 ]
  exit $?
}
