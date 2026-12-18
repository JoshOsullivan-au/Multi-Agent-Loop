# Multi-Agent Loop

![Vintage cartoon workshop: a conductor directs three robot workers along a looping conveyor belt, an owl inspector approves one gear, a cracked gear returns to a worker, and a guard dog sits on a locked safe](assets/readme-hero.webp)

A [Claude Code](https://code.claude.com/docs) plugin that gives one goal to several agents and proves the result before it calls the work done.

The picture shows how it works. The conductor is the orchestrator: it plans the work and gives each robot one task. The owl is a reviewer who did not build the part. The cracked gear goes back to the worker who made it. The dog guards your secrets.

[Install](#install) · [First run](#your-first-run) · [How it works](#how-a-run-works) · [Commands](#commands) · [Hooks](#what-the-hooks-do) · [Cost](#cost) · [Limits](#known-limits)

## Why it exists

An agent can tell you that the tests pass when it did not run them. It can also fix the fault you reported and break something next to it. With one agent you may notice. With five agents you get five confident reports, and somebody has to check them all.

This plugin treats each report as a claim and asks for evidence:

- **The check comes first.** You agree on one command that decides when the work is done. It must fail before the work starts, because a check that never failed proves nothing.
- **The orchestrator runs the check again.** It does not accept a worker's "exit 0". It runs the same command and compares the two results.
- **A fresh agent reviews the result.** The reviewer did not write the code and does not know the builder's reasons, so it can question them.
- **Hooks hold the session open.** While a run is open, a failed check sends Claude back to work with the output. After two blocks the hook lets the session end, with a warning.

## Install

Type these two lines in Claude Code:

```
/plugin marketplace add JoshOsullivan-au/multi-agent-loop
/plugin install multi-agent-loop@multi-agent-loop
```

Then start a new session, so that the hooks load.

| You need | For |
|---|---|
| Claude Code 2.1.292 or newer | Everything |
| bash, and Perl with `JSON::PP` (part of core Perl) | The hooks and the command-line tools |
| [uv](https://docs.astral.sh/uv/) | Batches only |

The plugin runs on macOS and Linux. On Windows, use WSL.

## Your first run

Describe the work in your own words. Claude loads the main skill when the task is a good fit:

> The date parser and the CSV export both have failing tests. They don't share any files. Fix each one with its own agent, and prove that both fixes work.

Claude then writes the done check, starts one builder for each bug, reruns their checks and asks a reviewer to look at the joined change.

You can also name the skill, or open the run yourself with `/multi-agent-loop:start`.

### What the proof looks like

This example is made up, but the output has the same form as a real run. A launcher sometimes hangs. The check runs on the broken code first:

```
mal-rerun --red "/data/mal" "s1" -- bash verify-launch.sh
  FAIL 1 hang: still running after 10 s
  exit=1
  RED ok
```

`RED ok` means that the check can see the fault. A builder then fixes the launcher and reports `exit=0`. The orchestrator tests that claim:

```
mal-rerun --claim 0 -- bash verify-launch.sh
  FAIL 5 leftovers: 1 process still running
  exit=1
  MISMATCH claim=0 actual=1
```

The hang is gone, but the fix left a process behind. The task goes back to the builder with this output. The [full example](plugins/multi-agent-loop/skills/multi-agent-loop/references/example.md) follows the run to the end.

### When to use one agent

Stay in one session when the parts depend on each other, or when a few tool calls can finish the job. Each extra agent costs tokens and loses some context in the handover. The skill tells Claude the same thing.

## How a run works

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

1. **Set the target.** Write the goal, the limits and the done check. Run the check and see it fail.
2. **Split the work.** Each task gets its own files and its own check. Two tasks that need the same file become one task, or they run in order.
3. **Build.** The workers start together. Each one sees only its brief and the project's `CLAUDE.md`.
4. **Rerun.** The orchestrator repeats each check. After three failed returns on the same check, it stops and asks you.
5. **Join and review.** The whole check runs on the merged work, because parts that pass alone can fail together. Then a fresh reviewer looks for what the check missed.
6. **Close.** A finding that can be reproduced becomes a new check, and the loop starts again. When no serious finding is left, the run records what it learned and closes.

The lessons go into a file that the next run reads, so the same mistake is less likely to cost you twice.

### The agents

| Agent | Default model | Job |
|---|---|---|
| `orchestrator` | Fable, high effort | Plans, briefs and judges. Your main session usually does this job |
| `builder` | Opus, high | Takes one task, with its own files and its own done check |
| `reviewer` | Sonnet, medium | Looks for what the fix and its check miss |
| `judge` | Opus, high | Scores the candidates in an arena |
| `lookup` | Haiku, low | Searches and extracts. It cannot change files |

Use `/multi-agent-loop:setup` to change a model or an effort level. The [model notes](plugins/multi-agent-loop/skills/multi-agent-loop/references/models.md) list the model IDs, the prices and the settings that override these defaults.

## Commands

Claude can load most of these when it needs them. You can also type them. Only you can start `setup`.

**Run the loop**

| Command | Use it to |
|---|---|
| `/multi-agent-loop:start` | Open a run and read the lessons that match the task |
| `/multi-agent-loop:verify` | Write the done check, prove that it fails, or test a claim |
| `/multi-agent-loop:pause` | Stop with a note for later, or continue a paused run |
| `/multi-agent-loop:learn` | Read, add or tidy lessons |
| `/multi-agent-loop:end` | Close the run |
| `/multi-agent-loop:setup` | Choose the model and effort for each role |

**Choose another pattern**

| Command | Use it when |
|---|---|
| `/multi-agent-loop:arena` | A hard design has several good answers. Three agents try it, a judge scores them, and the best parts are combined |
| `/multi-agent-loop:swarm` | The job is wide: a large search, a race between ideas, or one change in many files |
| `/multi-agent-loop:interrogate` | A change is risky. Several reviewers try to break it, and only faults that a rerun proves count |
| `/multi-agent-loop:batch` | You have many separate prompts that need no tools. They go through the Message Batches API at half price |

## What the hooks do

A prompt is a request, and a model can ignore it. A hook is code that Claude Code runs each time.

**In every session**

- The secret guard blocks a Bash command that can print a secret, such as `cat .env` or a secret manager whose output is not captured. It names a safe form to use instead.
- At the start of a session, the plugin creates its lessons file if there is none. It also tells Claude about a run that is open in this session or paused in this folder.

**Only while a run is open**

| Gate | What it needs | It stops blocking after |
|---|---|---|
| Session end | The done check passes, and the run recorded a lesson or a reason for none | 2 blocks |
| Task complete | The check recorded for that task passes | 3 blocks for each task |
| Agent report | A builder or reviewer gives an exit code, or says what blocks it | 2 blocks for each agent |

Each gate has a block limit, so it cannot trap your session. When a gate reaches its limit, it warns that the problem is still there.

Open `/plugin` and select this plugin to change its two options. You can set the secret guard to off, or change the 90-second time limit of the done check.

## Your data

The plugin keeps lessons, role settings and run state in its own folder under `~/.claude/plugins/data/`. To use another folder, set `MAL_HOME` in the `env` block of your Claude Code settings.

The hooks and tools send nothing over the network, with one exception: `mal-batch` calls the Claude API when you submit or read a batch.

If you uninstall the plugin, Claude Code deletes that folder. Add `--keep-data` to keep your lessons.

## Cost

Several agents use several times the tokens of one session. These habits keep the cost down:

- Use the loop for work where a wrong result costs more than the extra tokens.
- Run `/multi-agent-loop:setup small` for routine work. It lowers the effort of each role by one step.
- Send bulk prompts through a batch. A batch is billed to your Claude API account, not to a Claude subscription. `mal-batch` sends nothing until you give it a cost limit.

## Known limits

- **The secret guard reads command text.** It catches accidents. It cannot see inside `python -c` or a remote shell, and it does not stop a person who wants to bypass it. The [notes on secrets](plugins/multi-agent-loop/skills/multi-agent-loop/references/secrets.md) list what it misses.
- **A check proves only what it tests.** A weak done check gives you a weak guarantee. The review step exists for this reason.
- **The evals are small.** We ran two cases on 2026-12-18 with Sonnet 5.5, three times each. One has two bugs, and the other has a fault with an unknown cause. All six runs passed, but both cases use tiny test projects.
- **The gates have no real-model eval yet.** Their tests use the real Claude Code CLI with a stub model, because the eval sandbox blocks the `mal-*` tools.

## Contribute

Found a command that the guard should block, or a gate that blocked you by mistake? [Open an issue](https://github.com/JoshOsullivan-au/multi-agent-loop/issues) with the command or the output, and remove any secret first. [CONTRIBUTING](CONTRIBUTING.md) explains how to run the tests and what a change needs. The [changelog](CHANGELOG.md) lists each release.

## Credits and license

[MIT](LICENSE). The arena, swarm and interrogate patterns, and several other ideas, are adapted from [pstack](https://github.com/cursor/plugins/tree/main/pstack) by Lauren Tan. [NOTICE](NOTICE) has the details.
