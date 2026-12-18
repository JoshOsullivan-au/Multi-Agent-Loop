# Multi-Agent Loop

![Vintage cartoon workshop: a conductor directs three robot workers along a looping conveyor belt, an owl inspector approves one gear, a cracked gear returns to a worker, and a guard dog sits on a locked safe](assets/readme-hero.webp)

A [Claude Code](https://code.claude.com/docs) plugin that runs several agents on one goal and proves the result.

Agents say "done" too early. In this loop a report is only a claim. Each run has a done check that failed before the work started, the orchestrator reruns that check itself, a fresh agent reviews the result, and hooks hold the session until the check passes.

```mermaid
flowchart LR
  A[Goal and done check] --> B[Check fails first]
  B --> C[Split into tasks with separate files]
  C --> D[Workers build]
  D --> E{Orchestrator reruns the check}
  E -- fails --> D
  E -- passes --> F[Fresh review]
  F -- proven finding --> B
  F -- nothing high left --> G[Record lessons and close]
```

## Install

```
/plugin marketplace add JoshOsullivan-au/multi-agent-loop
/plugin install multi-agent-loop@multi-agent-loop
```

You need Claude Code 2.1.292 or newer, bash, and Perl with `JSON::PP` (part of core Perl). Batches also need [uv](https://docs.astral.sh/uv/). It runs on macOS and Linux; on Windows use WSL.

## Use

Ask for the work in your own words: "split this over several agents and verify it". Claude loads the main skill when the task fits. You can also start a part yourself:

| Command | What it does |
|---|---|
| `/multi-agent-loop:start` | Open a run, read the lessons that match |
| `/multi-agent-loop:verify` | Write the done check, prove that it fails, rerun a claim |
| `/multi-agent-loop:arena` | Same task to several agents, then judge and combine |
| `/multi-agent-loop:swarm` | Wide search, race, or one change in many files |
| `/multi-agent-loop:interrogate` | Agents try to break a change; only proven faults count |
| `/multi-agent-loop:batch` | Many single prompts through the Message Batches API at half price |
| `/multi-agent-loop:pause` | Stop with a resume note, or take a run over |
| `/multi-agent-loop:learn` | Read, write and tidy lessons |
| `/multi-agent-loop:end` | Close the run |
| `/multi-agent-loop:setup` | Choose the model and effort for each role |

## Roles

| Agent | Default model | Job |
|---|---|---|
| `orchestrator` | Fable, high effort | Plans, briefs and judges. Your main session can do this instead |
| `builder` | Opus, high | One task, its own files, one done check |
| `judge` | Opus, high | Scores the candidates of an arena |
| `reviewer` | Sonnet, medium | Finds what the fix and its check miss |
| `lookup` | Haiku, low | Search and extraction |

The [model notes](plugins/multi-agent-loop/skills/multi-agent-loop/references/models.md) have IDs, prices and the settings that override these.

## What the hooks do

**In every session:** the secret guard blocks a Bash command that can print a secret, such as a secret manager with output that is not captured, or `cat .env`. At session start the plugin creates its lessons file if there is none, and tells Claude about a run that is open or paused here.

**Only while a run is open:** the Stop gate runs your done check before the session can end, a task with its own check closes only when that check passes, and a builder or reviewer must report a real exit code. Each gate gives up after 2 or 3 blocks and says so, so it cannot trap a session.

Set the options under this plugin in `/plugin`: turn the secret guard off, or change the 90 second limit of the done check.

The guard reads command text. It stops accidents, not a determined bypass; [its limits](plugins/multi-agent-loop/skills/multi-agent-loop/references/secrets.md) are listed.

## Your data

Lessons, role settings and run state are in the plugin's data folder under `~/.claude/plugins/data/`. Set `MAL_HOME` in the `env` block of your Claude Code settings to use another folder. The hooks and tools send nothing over the network, except `mal-batch`, which calls the Claude API when you submit or read a batch. Uninstalling the plugin deletes its data folder unless you use `--keep-data`.

## Cost

Several agents use several times the tokens of one session. The skill tells Claude to stay in one session when the parts depend on each other or the task is small. `/multi-agent-loop:setup small` lowers the effort of every role. A batch is billed to your API account, and `mal-batch` sends nothing without a cost limit.

## Credits and license

[MIT](LICENSE). Several patterns are adapted from [pstack](https://github.com/cursor/plugins/tree/main/pstack) by Lauren Tan; see [NOTICE](NOTICE). To change the plugin, read [CONTRIBUTING](CONTRIBUTING.md).
