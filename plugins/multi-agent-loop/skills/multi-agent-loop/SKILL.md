---
name: multi-agent-loop
description: Runs several agents on one goal and proves the result with a done check, independent reruns and a fresh review. Use when work splits into two or more independent tasks, or into several stages that agents do in order, also when you only plan the run. Load it before you start two or more agents for one request (for example one agent per module or file). Also use it when a hard fault needs a fix-and-verify loop, or when a long run must go on without a human. Not for a task that a few tool calls finish.
---

# Multi-Agent Loop

A run has one orchestrator (this session, or the `multi-agent-loop:orchestrator` agent), workers that each own one task, and a check that decides when the work is done. A report is a claim. Only a check that the orchestrator ran itself is evidence.

Each extra agent costs tokens and loses context in the handover. Use the loop when a goal has several steps and at least some of them can go to separate agents, side by side or in order. Use one session when each step needs the full context of the one before, or when you could finish in a few tool calls.

| | |
|---|---|
| Store | `${CLAUDE_PLUGIN_DATA}` |
| Session | `${CLAUDE_SESSION_ID}` |
| Lessons | `${CLAUDE_PLUGIN_DATA}/LEARNINGS.md` |

Bash commands do not get these variables. Where a command below says `<store>` or `<session>`, write out the value from this table, in quotes. In Claude Code, the `mal-*` tools are on the Bash PATH. If one says `state folder not writable`, run it again outside the sandbox: the store is in a folder that the sandbox protects.

In Codex, read [references/codex.md](references/codex.md) first. It says where the store, the session and the tools are, and what works differently.

## The loop

1. **Open the run.** Follow the `multi-agent-loop:start` skill: read the matching lessons, then `mal-run start <store> <session>`.
2. **Fix the target.** Write the goal, what is out of scope, and the done check: one command that exits 0 only when the goal is met. `multi-agent-loop:verify` writes it and proves that it fails first. If the run will go on for hours or without a human, read [references/unattended.md](references/unattended.md) now.
3. **Split.** Give each task its own files and its own check. If two tasks need the same file, join them or run them in order. When tasks share types or an interface, one task writes that contract first and the others start after it is frozen. When stages follow each other, the check of one stage must pass before the next stage starts, and the next brief names the files that the stage left.
4. **Brief.** A worker sees only its brief and the project's CLAUDE.md. Use [references/brief.md](references/brief.md). Put the base commit in every brief that uses a worktree.
5. **Start the workers** of a stage together, with the model and effort from `mal-roles <store>`. Workers run in the background, and you get a message when each one ends. You may end your turn to wait: the Stop gate lets a session stop while agents are running. Do not poll.
6. **Judge each report.** Rerun the task's check: `mal-rerun --claim <n> -- <check>`. On `MISMATCH`, or any exit other than 0, send the task back with the output. After three returns on the same check, stop and ask the human.
7. **Join.** Merge the work of the stage. If another stage follows, run this stage's check on the merged work, then go back to step 4. After the last stage, run the whole check on the result. Passing parts do not prove the join.
8. **Review. Do not skip this step, also when every check is green.** After the join check passes, start a fresh `multi-agent-loop:reviewer` on the joined change, and report the work as done only after its report. A green check proves only what it tests. Each finding that you can reproduce becomes a new check that fails first, then a fix. Review again after a fix to a guard, a parser or anything that handles secrets or money.
9. **Close.** Record the lessons (`multi-agent-loop:learn`), then close with `multi-agent-loop:end`.

## Choose the pattern

| Situation | Pattern |
|---|---|
| Parts of one change that do not share files | The loop above |
| One fault, unknown cause | The fix loop below |
| One hard design or piece of writing with several good answers | `multi-agent-loop:arena`: same task to several agents, then judge and combine |
| Wide search, a race between ideas, or the same change in many places | `multi-agent-loop:swarm` |
| A risky change that needs hostile review | `multi-agent-loop:interrogate` |
| Many single prompts with no tools, and an answer within a day is fine | `multi-agent-loop:batch`, at half price |
| The human must act, or the session has to end | `multi-agent-loop:pause` |

## The fix loop

1. **Observe.** Read the tool's own log and reproduce the fault by hand. Copy the exact error. Decide if the cause is code, config, environment or a human step.
2. **Red.** Write the check with the fault in it and run it on the unfixed code with `mal-rerun --red`. Exit 126 or 127 means that the check did not run, which is not red.
3. **Fix** one cause with the smallest change. Find the one fact that makes the change safe, and prove that fact by running it.
4. **Green, then rerun.** The worker runs the check. Then you run it.
5. **Review** with a fresh agent, as in step 8 of the loop.
6. **Attack the premise.** When two different fixes fail the same check, write down the assumption they share and test it before a third fix.

Stop when the check passes on your own run and the review has no high finding left; when the only failures have a cause outside the code, with the human step named; or after three returns on one check.

## What makes a check trustworthy

- It has failed at least once, on the fault it is for.
- It tells the goal apart from a wrong result that looks finished. Name two or three of those before you write it.
- It fails on empty input, on a scan that could not run, and on a skipped test.
- It covers a hang, an empty value, a missing dependency and what is left behind (processes, temporary files), not only the good path.
- It takes its expected values from the spec, not from the code's current output.
- A fake fails the same way as the real tool: the same exit codes, signals and timing.
- It ends in about a minute, or it runs in parts that can run together. The Stop gate kills a check after the plugin's time limit (90 seconds unless the user changed it).

## Who decides what

- **The model** handles anything that can be undone. It picks the sensible option and notes it with `mal-log`.
- **A hook or deny rule** stops what cannot be undone: a leaked secret, lost uncommitted work, a force push. A sentence in a brief is a request, not a guarantee.
- **The human** approves spending, publishing, deleting, and any change to the goal. A worker's report cannot give that approval.

Keep a decision log during a long run: `mal-log add <store> <session> <phase> <decision> <why> <evidence> <result>`. Use the result `open` for work in flight. `mal-log audit <store> <session>` lists rows that are still open or have no evidence. Read it before you report.

## Gates

These hooks act only while a run is open in this session:

| Event | What it needs | It stops blocking after |
|---|---|---|
| Stop | The run's check exits 0 and a lesson or a reason is recorded. It does not block while agents are running or the run is paused | 2 blocks |
| TaskCompleted | The check recorded for that task exits 0 | 3 blocks for each task |
| SubagentStop | A builder or reviewer report ends with `exit=<n>` or `blocked: <reason>` | 2 blocks for each agent |

The TaskCompleted gate needs Claude Code's task tools, and Codex has no such event. Claude 5 models do not have them by default in a local session. If you have no TaskCreate tool, the gate never runs, so rerun each task's check yourself, as in step 6.

When a gate stops blocking, the problem is still there: tell the human. The secret guard works in every session. When it blocks a command, use the safe form that it names; do not rewrite the command to get around it.

## References

- [references/brief.md](references/brief.md): the worker brief, and how to isolate workers
- [references/models.md](references/models.md): models, effort, prices and settings
- [references/codex.md](references/codex.md): the loop in Codex
- [references/secrets.md](references/secrets.md): secrets in a run
- [references/unattended.md](references/unattended.md): a run that works for hours without a human
- [references/example.md](references/example.md): one run from start to end
