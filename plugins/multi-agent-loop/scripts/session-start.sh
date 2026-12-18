#!/bin/bash
# SessionStart hook. Copies the seed lessons file when there is none (never overwrites), then
# prints, for the model to read, an open run of this session or a paused run of this folder.
. "$(dirname "$0")/lib.sh" || exit 0
# shellcheck disable=SC2034  # read by mal_field
HOOK_JSON=$(cat 2>/dev/null)
mal_store || exit 0
if ! perl -MJSON::PP -e 1 2>/dev/null; then
  echo "multi-agent-loop: perl with JSON::PP is missing, so its gates and its secret guard are off. Tell the user."
  exit 0
fi

seed="$(dirname "$0")/../seed/LEARNINGS.md"
if [ -f "$seed" ] && [ ! -e "$STORE/LEARNINGS.md" ] && mkdir -p "$STORE" 2>/dev/null; then
  # Copy to a temp name, then hard-link: ln fails when another session was first.
  tmp="$STORE/.seed.$$"
  cp "$seed" "$tmp" 2>/dev/null && ln "$tmp" "$STORE/LEARNINGS.md" 2>/dev/null
  rm -f "$tmp" 2>/dev/null
fi

SID=$(mal_field session_id)
cwd=$(mal_field cwd)
# Claude Code fills in the plugin paths when a skill loads. Codex does not, so give them here.
# Codex is the one that sets PLUGIN_ROOT next to CLAUDE_PLUGIN_ROOT.
if [ -n "${PLUGIN_ROOT:-}" ] && [ "$PLUGIN_ROOT" = "${CLAUDE_PLUGIN_ROOT:-}" ]; then
  echo "multi-agent-loop values for its skills. Store: $STORE"
  echo "Session: $SID"
  printf 'Tools: %s (start a command that uses them with: export PATH=%q:"$PATH")\n' "$PLUGIN_ROOT/bin" "$PLUGIN_ROOT/bin"
  [ -f "${CODEX_HOME:-$HOME/.codex}/agents/multi-agent-loop-builder.toml" ] || [ -f "$cwd/.codex/agents/multi-agent-loop-builder.toml" ] ||
    echo "Its agents are not installed yet. Follow the multi-agent-loop:setup skill before a run."
fi
if mal_session_ok "$SID" && [ -f "$STORE/state/$SID/run-marker" ]; then
  note=$(sed -n 1p "$STORE/state/$SID/paused" 2>/dev/null)
  echo "This session has an active multi-agent-loop run. Load the multi-agent-loop skill before you go on."
  [ -z "$note" ] || echo "It is paused. Read the note $note, then run: mal-run resume \"$STORE\" $SID"
  [ ! -s "$STORE/state/$SID/done-check" ] || echo "Its done check: $(sed -n 1p "$STORE/state/$SID/done-check")"
  exit 0
fi
[ -n "$cwd" ] || exit 0
for paused in "$STORE"/state/*/paused; do
  # -ef also matches when one of the two paths goes through a symlink.
  [ -f "$paused" ] && [ "$(sed -n 2p "$paused")" -ef "$cwd" ] || continue
  old=$(basename "$(dirname "$paused")")
  echo "A multi-agent-loop run is paused in this folder (note: $(sed -n 1p "$paused"))."
  echo "To take it over, if the user asks for that work: mal-run resume \"$STORE\" $SID --from $old"
done
exit 0
