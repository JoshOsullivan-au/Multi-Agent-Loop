# The loop in Codex

The steps and the checks are the same as in Claude Code. These parts differ.

## Before the first run

1. The user reviews and trusts this plugin's hooks in `/hooks`. Until then Codex skips them, so there is no secret guard, no gate and no `multi-agent-loop values` text. Codex 0.179.0 asks again after every update of the plugin, also when no hook changed.
2. Follow `multi-agent-loop:setup` once. It writes the plugin's agents to the Codex agents folder, because a Codex plugin cannot bring its own. Start a new session after it.
3. With many skills installed, Codex can leave this one out of the list that the model sees. Then the user starts the loop by name: `$multi-agent-loop:multi-agent-loop`.

## Where things are

At the start of a session a hook prints the lines `multi-agent-loop values`, with the store, the session and the tool folder. Use them wherever a skill says `<store>`, `<session>`, `${CLAUDE_PLUGIN_DATA}` or `${CLAUDE_SESSION_ID}`. The tools are not on the PATH, so start each command that uses one with the `export PATH=...` text from the `Tools:` line.

Always use the store from that line, also when the user limits the work to one folder: that limit is about the project's files. The Stop and report gates read only this store, so a run in another folder has no gates, and its lessons are lost.

The store is outside the project, so the sandbox can refuse to write there. Ask to run that command outside the sandbox. To avoid the question, the user can add the store to `writable_roots` under `[sandbox_workspace_write]` in `config.toml`.

## Agents

- Start an agent by its full name, such as `multi-agent-loop:builder`, as the agent type. Its file sets the model and the effort, so leave both out of the call.
- A worker must see only its brief. When the agent tool has `fork_turns`, set it to `none`.
- Wait for the agents with the agent tool before you end your turn. Codex does not tell the Stop gate which agents are running, so the gate blocks a turn that ends early.
- The agent tool has no worktree option. When workers need to commit, make one worktree for each with `git worktree add` and put its path in the brief.
- If an agent name is unknown, the setup did not run, or the session started before it.

## Names

| A skill says | In Codex |
|---|---|
| Agent call | the agent tool (`spawn_agent`) |
| Edit tool | the patch tool |
| SendMessage | the agent tool's follow-up call (`followup_task`) |
| CLAUDE.md | AGENTS.md |
| `/multi-agent-loop:review-panel` | not available: use `multi-agent-loop:interrogate` |
| TaskCompleted gate | not available: rerun the check of each task yourself |

`multi-agent-loop:batch` sends prompts to the Claude API also when you use it from Codex. It needs a Claude API account.
