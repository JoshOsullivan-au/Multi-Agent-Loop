#!/bin/bash
# Codex support. First the parts that need no Codex. Then the real Codex CLI installs the plugin
# in a throwaway profile and runs its hooks, with a local stub as the model: no login, no cost.
. "$(dirname "$0")/lib.sh"
unset CODEX_HOME CODEX_THREAD_ID PLUGIN_ROOT PLUGIN_DATA
in_codex() { run env CODEX_THREAD_ID=t-1 /bin/bash "$PLUGIN/bin/$1" "${@:2}"; }

# Roles: each tool gets its own models.
mal mal-roles "$STORE"
has "Claude Code keeps its models" "$OUT" "builder opus high default"
in_codex mal-roles "$STORE"
has "Codex gets an OpenAI orchestrator" "$OUT" "orchestrator gpt-6.3-astra medium default"
has "Codex gets an OpenAI builder" "$OUT" "builder gpt-6.2-sol high default"
has "Codex gets an OpenAI lookup" "$OUT" "lookup gpt-6-luna high default"
hasnt "no Claude model in Codex" "$OUT" "opus"
hasnt "the Claude batch tool has no role in Codex" "$OUT" "batch"
echo 'builder = gpt-6.1-sol xhigh' >"$STORE/roles.conf"
in_codex mal-roles "$STORE" builder
has "roles.conf takes an OpenAI model in Codex" "$OUT" "gpt-6.1-sol xhigh"
mal mal-roles "$STORE"
is_rc "an OpenAI model is refused in Claude Code" 1
echo 'builder = opus high' >"$STORE/roles.conf"
in_codex mal-roles "$STORE"
is_rc "a Claude model is refused in Codex" 1

# Claude Code started from a Codex shell inherits CODEX_THREAD_ID. Its own copy of the plugin still
# counts as Claude Code.
rm -f "$STORE/roles.conf"
mkdir -p "$WORK/claude home/plugins" && cp -R "$PLUGIN" "$WORK/claude home/plugins/mal"
CLAUDE_COPY="$WORK/claude home/plugins/mal"
run env CODEX_THREAD_ID=t-1 CLAUDE_CONFIG_DIR="$WORK/claude home" /bin/bash "$CLAUDE_COPY/bin/mal-roles" "$STORE" builder
has "Claude Code inside Codex keeps its models" "$OUT" "opus high"
run env CLAUDE_CONFIG_DIR="$WORK/claude home" /bin/bash "$CLAUDE_COPY/bin/mal-codex-agents" "$STORE" "$WORK/from claude"
has "agents written from a Claude Code copy get OpenAI models" "$(cat "$WORK/from claude/multi-agent-loop-builder.toml")" 'model = "gpt-6.2-sol"'
# A name that Codex did not fill in is not a folder.
in_codex mal-roles '${CLAUDE_PLUGIN_DATA}'
is_rc "a store name that is not filled in is refused" 1
has "the refusal says where the store is" "$ERR" "multi-agent-loop values"

# Agents: written for Codex from the same files that Claude Code uses.
AGENTS="$WORK/codex agents"
echo 'builder = gpt-6.1-sol xhigh' >"$STORE/roles.conf"
in_codex mal-codex-agents "$STORE" "$AGENTS"
is_rc "the agents are written" 0
for name in orchestrator builder judge reviewer lookup; do
  exists "agent $name" "$AGENTS/multi-agent-loop-$name.toml"
  has "agent $name keeps its full name" "$(cat "$AGENTS/multi-agent-loop-$name.toml")" "name = \"multi-agent-loop:$name\""
done
toml=$(cat "$AGENTS/multi-agent-loop-builder.toml")
has "the model comes from roles.conf" "$toml" 'model = "gpt-6.1-sol"'
has "the effort comes from roles.conf" "$toml" 'model_reasoning_effort = "xhigh"'
has "the builder starts no agents" "$toml" "Do not start other agents"
has "the judge only reads" "$(cat "$AGENTS/multi-agent-loop-judge.toml")" "Do not change any file"
# Every file is valid TOML, also with odd characters in an agent. tomllib needs Python 3.11.
cp -R "$PLUGIN" "$WORK/odd"
printf 'Odd: \303\251 "q" \\ \177 \001\n' >>"$WORK/odd/agents/lookup.md"
run env CODEX_THREAD_ID=t-1 /bin/bash "$WORK/odd/bin/mal-codex-agents" "$STORE" "$WORK/odd out"
hasnt "no raw control character in the TOML" "$(LC_ALL=C tr -dc '\177\001' <"$WORK/odd out/multi-agent-loop-lookup.toml" | od -An -tx1)" "7f"
if python3 -c 'import tomllib' 2>/dev/null; then
  run python3 -c 'import pathlib, sys, tomllib
for p in pathlib.Path(sys.argv[1]).glob("*.toml"): tomllib.loads(p.read_text("utf-8"))' "$WORK/odd out"
  is_rc "the agent files are valid TOML" 0
fi
echo 'builder = inherit high' >"$STORE/roles.conf"
in_codex mal-codex-agents "$STORE" "$AGENTS"
is_rc "a second run replaces its own files" 0
hasnt "inherit leaves the model out" "$(cat "$AGENTS/multi-agent-loop-builder.toml")" "model = "
echo 'name = "mine"' >"$AGENTS/multi-agent-loop-judge.toml"
in_codex mal-codex-agents "$STORE" "$AGENTS"
is_rc "a file from someone else stops it" 1
has "the other file is untouched" "$(cat "$AGENTS/multi-agent-loop-judge.toml")" "mine"
rm -f "$STORE/roles.conf"

# SessionStart: Codex does not fill in the plugin's paths in a skill, so the hook gives them.
event=$(json session_id="$SID" cwd="$WORK" hook_event_name=SessionStart)
hook session-start.sh "$event"
empty "Claude Code gets no extra text" "$OUT"
hook session-start.sh "$event" PLUGIN_ROOT="$PLUGIN" CODEX_HOME="$WORK/none"
has "Codex gets the store" "$OUT" "Store: $STORE"
has "Codex gets the session" "$OUT" "Session: $SID"
has "Codex gets the tools" "$OUT" "$PLUGIN/bin"
has "Codex hears that the agents are missing" "$OUT" "multi-agent-loop:setup"
hook session-start.sh "$event" PLUGIN_ROOT="$WORK/other"
empty "the PLUGIN_ROOT of another tool adds no text" "$OUT"
# The PATH line works as printed, also when the folder name holds shell characters.
ODD_ROOT="$WORK/a \$x \"q\" 'r'"
cp -R "$PLUGIN" "$ODD_ROOT"
hook session-start.sh "$event" PLUGIN_ROOT="$ODD_ROOT" CLAUDE_PLUGIN_ROOT="$ODD_ROOT" CODEX_HOME="$WORK/none"
line=$(printf '%s\n' "$OUT" | sed -n 's/^Tools:.*with: \(export .*\))$/\1/p')
run /bin/bash -c "$line"' && command -v mal-run'
has "the printed PATH line finds the tools" "$OUT" "$ODD_ROOT/bin/mal-run"
mkdir -p "$WORK/some/agents" && cp "$AGENTS/multi-agent-loop-builder.toml" "$WORK/some/agents/"
hook session-start.sh "$event" PLUGIN_ROOT="$PLUGIN" CODEX_HOME="$WORK/some"
hasnt "no setup note when the agents are there" "$OUT" "multi-agent-loop:setup"

# The real CLI.
CODEX=$(command -v codex) || { [ "$FAILS" -eq 0 ] || finish; echo "codex is not installed"; exit 77; }
python3 "$REPO/tests/stub_codex.py" "$WORK/port" "$WORK/requests.jsonl" >/dev/null 2>"$WORK/stub.err" &
STUB=$!
trap 'kill $STUB 2>/dev/null; wait $STUB 2>/dev/null; rm -rf "$WORK"' EXIT
for _ in $(seq 50); do [ -s "$WORK/port" ] && break; sleep 0.1; done
[ -s "$WORK/port" ] || { [ "$FAILS" -eq 0 ] || finish; echo "no local port: $(tail -n 1 "$WORK/stub.err")"; exit 77; }

mkdir -p "$WORK/home/.codex" "$WORK/project"
echo 'DEMO_VALUE=canary-12345' >"$WORK/project/.env"
# cli ARGS: Codex with its own home folder. It never sees the real profile.
cli() {
  (cd "$WORK/project" && env -i HOME="$WORK/home" CODEX_HOME="$WORK/home/.codex" PATH="$PATH" \
    TMPDIR="$WORK" MAL_HOME="$STORE" "$CODEX" "$@" </dev/null)
}
run cli plugin marketplace add "$REPO"
is_rc "Codex reads the marketplace" 0
run cli plugin add multi-agent-loop@multi-agent-loop
is_rc "Codex installs the plugin" 0
run cli plugin list
has "Codex shows this version" "$OUT" "$(sed -n 's/.*"version": "\(.*\)".*/\1/p' "$PLUGIN/.codex-plugin/plugin.json")"
run env CODEX_THREAD_ID=t-1 /bin/bash "$PLUGIN/bin/mal-codex-agents" "$STORE" "$WORK/home/.codex/agents"

# session NAME PROMPT [ARGS]: one headless run.
session() {
  cli exec ${4:+resume "$4"} --json --skip-git-repo-check -m gpt-6.1-sol -c model_provider=stub \
    -c "model_providers.stub={name=\"stub\",base_url=\"http://127.0.0.1:$(cat "$WORK/port")/v1\",wire_api=\"responses\"}" \
    --dangerously-bypass-hook-trust "$2" >"$WORK/$1.jsonl" 2>"$WORK/$1.err"
}
thread() { sed -n 's/.*"thread_id":"\([^"]*\)".*/\1/p' "$WORK/$1.jsonl" | head -n 1; }
read_all() { cat "$WORK/$1.jsonl" "$WORK/$1.err"; }

session guard SCENARIO-GUARD
has "the guard blocks the command" "$(cat "$WORK/requests.jsonl")" "blocked by rule env-file"
hasnt "the secret stays out of the transcript" "$(read_all guard; cat "$WORK/requests.jsonl")" "canary-12345"
has "the model gets the store" "$(cat "$WORK/requests.jsonl")" "Store: $STORE"
has "the model gets its session" "$(cat "$WORK/requests.jsonl")" "Session: $(thread guard)"
has "the guard session ends" "$(read_all guard)" "turn.completed"

# Without MAL_HOME the store is in the Codex profile, as the README says.
(STORE='' session place SCENARIO-GUARD)
exists "Codex keeps the store in its own profile" "$(ls -d "$WORK"/home/.codex/plugins/data/*/LEARNINGS.md 2>/dev/null | head -n 1)"

# A run opens on a thread that exists, then the same thread goes on.
id=$(thread guard)
mal mal-run start "$STORE" "$id"
mal mal-run set-check "$STORE" "$id" -- false
session stop SCENARIO-STOP "" "$id"
if [ "$(cat "$STORE/state/$id/stop-blocks" 2>/dev/null)" = 3 ]; then ok; else bad "Stop gate count: $(cat "$STORE/state/$id/stop-blocks" 2>/dev/null), expected 3" "$(read_all stop | tail -n 5 | cut -c1-600)"; fi
session seed SCENARIO-STOP
id=$(thread seed)
mal mal-run start "$STORE" "$id"
session agent SCENARIO-AGENT "" "$id"
if [ "$(cat "$STORE/state/$id"/report-blocks-* 2>/dev/null)" = 3 ]; then ok; else bad "report gate count: $(cat "$STORE/state/$id"/report-blocks-* 2>/dev/null), expected 3" "$(read_all agent | tail -n 5 | cut -c1-600)"; fi
finish
