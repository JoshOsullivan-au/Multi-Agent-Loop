# Multi-Agent Loop

![Vintage cartoon workshop: a conductor directs three robot workers along a looping conveyor belt, an owl inspector approves one gear, a cracked gear returns to a worker, and a guard dog sits on a locked safe](assets/readme-hero.webp)

This [Claude Code](https://code.claude.com/docs) plugin runs a multi-step job with a team of agents. One agent plans the work and hands it out, and the others build it. The planner runs their tests again before it accepts the work. Then an agent that had no part in the job reviews the result, and anything it finds goes back to be fixed.

Use it for anything that takes more than one step: building a feature, moving to a new library, chasing a bug, researching, writing or auditing.

[Uses](#what-you-can-run) · [Install](#install) · [First run](#your-first-run) · [How it works](#how-a-run-works) · [Commands](#commands) · [Hooks](#what-the-hooks-do) · [Long runs](#let-a-run-work-alone) · [Results](#results) · [Tokens](#tokens-and-long-runs) · [Batches](#batch-processing) · [Limits](#known-limits)

## The problem it solves

**When several agents work on one goal, you need to know that the finished work is right.**

Each subagent [works in its own context](https://code.claude.com/docs/en/sub-agents) and returns a summary to the main session. Anthropic's [best practices](https://code.claude.com/docs/en/best-practices) say to give Claude a check that it can run, such as a test, so that it can see for itself if the work is right.

This plugin builds that check into each step:

| Your question | How the plugin answers it |
|---|---|
| Did the tests pass? | The orchestrator runs the same check again and compares the exit codes |
| Can the check see the fault? | The check must fail on the fault before the work starts |
| Did anyone else look at the work? | A fresh agent, who did not see how the work was made, reviews the result |
| Does the check run every time? | While a run is open, hooks run it when Claude is about to stop |
| Does the next run learn from this one? | The run records a lesson, and later runs read it |

## What you can run

The loop is made for goals that take several steps and more than one agent. The steps can run in two ways, and one run can use both:

- **Side by side.** Three agents each move one module to a new library.
- **In order.** One agent settles a schema. The next one builds the writer on it, and the last one converts the old files. Each stage must pass its check before the next one starts.

The work does not have to be code. You need a goal, steps that separate agents can own, and a way to tell that the result is right. The loop also helps with a single fault that is hard to find.

| Work | Example | How it is checked |
|---|---|---|
| Build | Add an API, its client and its docs | The tests and an end-to-end run pass |
| Debug | Find why a job hangs one time in ten | A check that shows the hang, then passes after the fix |
| Refactor or migrate | Move 40 files to a new library | The tests pass before and after, and no old import is left |
| Research | Compare six vendors from their own documents | A second agent opens the source of each statement |
| Write | A report, a guide or a set of product pages | Required sections, working links and a review against the brief |
| Data | Clean and join several exports | Row counts, totals and required fields match |
| Audit | Review a change to sign-in or payments | Each finding has a command that reproduces it |
| Design | Choose between several good approaches | A rubric that is written before the work starts |

For results that need judgement, the check covers what can be measured, and a fresh reviewer or a judge scores the rest against a written brief.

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

> The date parser and the CSV export both have failing tests. They don't share any files. Fix each one with its own agent, and run the tests again at the end.

Claude then writes the done check, starts one builder for each bug, reruns their checks and asks a reviewer to look at the joined change.

You can also name the skill, or open the run yourself with `/multi-agent-loop:start`.

### An example check

This example is made up, but the output has the same form as a real run. A launcher sometimes hangs. The check runs on the broken code first:

```
mal-rerun --red "/data/mal" "s1" -- bash verify-launch.sh
  FAIL 1 hang: still running after 10 s
  exit=1
  RED ok
```

`RED ok` means that the check can see the fault. A builder then fixes the launcher and reports `exit=0`. The orchestrator runs the same check again:

```
mal-rerun --claim 0 -- bash verify-launch.sh
  FAIL 5 leftovers: 1 process still running
  exit=1
  MISMATCH claim=0 actual=1
```

The hang is gone, but the fix left a process behind. The task goes back to the builder with this output. The [full example](plugins/multi-agent-loop/skills/multi-agent-loop/references/example.md) follows the run to the end.

### One session or several agents

The skill helps Claude choose. It uses several agents when the steps can go to separate agents, side by side or in order. It stays in one session when each step needs the full context of the step before, or when a few tool calls finish the job. You can also choose for yourself: `/multi-agent-loop:start` opens a run on any task.

## How a run works

<img src="assets/how-a-run-works.webp" width="100%" alt="Cartoon workflow map with six steps. The orchestrator sets the target and splits the work. Builders A, B and C build. The orchestrator reruns the check, an owl reviews the result, and the orchestrator closes the run. A failed check returns to the builders. A confirmed finding returns to step 1 as a new check. Lessons go to the next run.">

1. **Set the target.** Write the goal, the limits and the done check. Run the check and see it fail.
2. **Split the work.** Each task gets its own files and its own check. Two tasks that need the same file become one task, or they run in order.
3. **Build.** The workers of a stage start together. Each worker sees only its brief and the project's `CLAUDE.md`. The next stage starts when the check of this stage passes.
4. **Rerun.** The orchestrator repeats each check. After three failed returns on the same check, it stops and asks you.
5. **Join and review.** The whole check runs on the merged work. Then a fresh reviewer looks for what the check missed.
6. **Close.** A finding that can be reproduced becomes a new check, and the loop starts again. When no serious finding is left, the run records what it learned and closes.

The lessons go into a file that the next run reads.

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
| `/multi-agent-loop:verify` | Write the done check, see it fail on the fault, or run an agent's check again |
| `/multi-agent-loop:pause` | Stop with a note for later, or continue a paused run |
| `/multi-agent-loop:learn` | Read, add or tidy lessons |
| `/multi-agent-loop:end` | Close the run |
| `/multi-agent-loop:setup` | Choose the model and effort for each role |

**Choose another pattern**

| Command | Use it when |
|---|---|
| `/multi-agent-loop:arena` | A hard design has several good answers. Three agents try it, a judge scores them, and the best parts are combined |
| `/multi-agent-loop:swarm` | The job is wide: a large search, a race between ideas, or one change in many files |
| `/multi-agent-loop:interrogate` | A change is risky. Several reviewers try to break it, and a fault counts when a second run shows it |
| `/multi-agent-loop:batch` | You have many separate prompts that do not need your files or commands. See [Batch processing](#batch-processing) |

## What the hooks do

A hook is code that Claude Code runs each time, whatever the model decides.

**In every session**

- The secret guard blocks a Bash command that can print a secret, such as `cat .env` or a secret manager whose output is not captured. It names a safe form to use instead.
- At the start of a session, the plugin creates its lessons file if there is none. It also tells Claude about a run that is open in this session or paused in this folder.

**Only while a run is open**

| Gate | What it needs | It stops blocking after |
|---|---|---|
| Session end | The done check passes, and the run recorded a lesson or a reason for none | 2 blocks |
| Task complete | The check recorded for that task passes | 3 blocks for each task |
| Agent report | A builder or reviewer gives an exit code, or says what blocks it | 2 blocks for each agent |

The task gate needs Claude Code's task tools, and Claude 5 models [do not have them by default](https://code.claude.com/docs/en/tools-reference#task-tool-availability) in a local session. To use this gate, start Claude Code with `CLAUDE_CODE_ENABLE_TODO_TOOLS=1 claude`. The other two gates work without it.

Each gate has a block limit, so it cannot trap your session. When a gate reaches its limit, it warns that the problem is still there.

Open `/plugin` and select this plugin to change its two options. You can set the secret guard to off, or change the 90-second time limit of the done check.

## Let a run work alone

<img src="assets/let-a-run-work-alone.webp" width="100%" alt="Cartoon night train that runs without its owner, who waves goodbye from a station house. A robot steers with a map and compass, another stamps tickets, a guard dog on a locked chest holds up a paw, a robot works on a star under a glass dome, an owl inspects a star, and a conductor leads from the roof.">

In [Rethinking Claude Code Best Practices](https://www.youtube.com/watch?v=vlfCjWuv4es) (17 minutes), Lydia Hallie of the Claude Code team explains how to leave Claude to work for hours. Her main point is that each job you stop doing must move to the model, the harness or the environment.

The table shows the jobs from the talk, and what this plugin does about each one.

| Job you used to do | What takes it over | What the plugin adds |
|---|---|---|
| Steer each step | A stronger model, with short and plain instructions | Briefs that hold only what the worker cannot see |
| Approve commands | Auto mode | Nothing. You choose the permission mode |
| Say no to dangerous commands | Deny rules | A secret guard, and [example deny rules](plugins/multi-agent-loop/settings/deny-rules.json) to copy |
| Limit what a command can reach | The sandbox, or a cloud session | Nothing. You set these up in Claude Code |
| Check the result | Tests, hooks and CI | A done check, reruns, a fresh review and gates |
| Start and follow each session | An orchestrator | The loop, with a strong model to judge and another to build |

Three ideas from the talk help most before a long run:

1. **Ask if you can take it back.** Code can be reverted. Lost work and a leaked key cannot, so they need a rule and not a reminder. In an Anthropic study that the talk cites, people caught about 14% of dangerous commands. Auto mode blocked 89%, so about one in ten still passed.
2. **Name the wrong results that look right.** A sign-in change can pass a quick test and still sign out every user. Write the check for that case first.
3. **See where the run waits for you.** That is the next job to hand over.

The plugin's [guide to unattended runs](plugins/multi-agent-loop/skills/multi-agent-loop/references/unattended.md) has the full list. Claude reads it before a long run.

## Your data

The plugin keeps lessons, role settings and run state in its own folder under `~/.claude/plugins/data/`. To use another folder, set `MAL_HOME` in the `env` block of your Claude Code settings.

The hooks and tools send nothing over the network, with one exception: `mal-batch` calls the Claude API when you submit or read a batch.

If you uninstall the plugin, Claude Code deletes that folder. Add `--keep-data` to keep your lessons.

## Results

We measured the loop on 2026-12-18 with Sonnet 5.5. Each test starts Claude Code in a small project and grades what it did.

### The same job, with and without the loop

The job is to fix two faults in two modules, with a separate agent for each, and to show that both fixes work.

| | Without the loop | With the loop |
|---|---|---|
| Runs | 4 | 3 |
| Job finished, and the main session saw the tests pass | 4 of 4 | 3 of 3 |
| A fresh agent reviewed the result before "done" | 0 of 4 | **3 of 3** |
| Average cost of a run | $0.28 | $0.39 |
| Average time of a run | 35 seconds | 78 seconds |

### Does it start at the right time?

We measured this on 2026-12-19 with version 1.2.0 and Sonnet 5.5.

| Request | Expected | Score |
|---|---|---|
| Two separate fixes, one agent each | Starts | 3 of 3 |
| A plan for tasks side by side | Starts | 7 of 8 |
| A plan for stages in order | Starts | 8 of 8 |
| A small question | Stays off | 4 of 4 |
| A short chain of small edits | Stays off | 4 of 4 |
| A one-line fault | Stays off | 3 of 3 |

To be sure that it starts, use `/multi-agent-loop:start`.

### What this tells you

Every run fixed both faults, with the loop and without it. With the loop, each run also had an independent review, for about 11 cents and 43 seconds more. The skill started in 18 of the 19 runs where it should, and stayed off in all 11 where it should.

The samples are small, and they come from small coding projects. We have not yet measured large codebases or the other kinds of work in [What you can run](#what-you-can-run). In the first table, the runs with the loop asked for the skill by name, and they used an earlier version of its text. The times include the graders, and the costs do not.

You can [run the evals yourself](CONTRIBUTING.md#run-the-checks). They call a real model and cost money.

## Tokens and long runs

Claude Code sends the whole conversation with each request, so token use grows with the length of the session. [Prompt caching](https://code.claude.com/docs/en/prompt-caching) makes the repeated part cheaper. Each agent adds its own conversation.

In [Anthropic's own data](https://www.anthropic.com/engineering/multi-agent-research-system), single agents used about 4 times the tokens of a chat, and multi-agent systems used about 15 times. Your number depends on the job.

### How the plugin keeps context small

| Method | What it saves |
|---|---|
| Workers get a brief, not the conversation | Each worker starts with the goal, its files, its check and the lessons that match |
| File reads stay with the worker | The main session gets the report, not each file that the worker opened |
| The `lookup` agent runs on Haiku without `CLAUDE.md` | Searches cost little and fill no space in the main session |
| Lessons are read by tag | Claude reads the rules that match the task, not the whole file |
| Old lessons are merged | When more than 15 are active, or one repeats, the plugin plans a tidy-up |
| Detail is in reference files | Claude opens the notes on models, secrets or briefs only when it needs them |
| A failed gate returns 20 lines | Claude sees the end of the output, not the full log |
| No polling | Claude gets a message when a worker ends, so it does not spend turns to ask |

### What happens when Claude compacts

When a session nears its context limit, Claude Code replaces the history with a summary. This is compaction. The plugin keeps the important state on disk, so a run does not depend on the summary:

- The open run, its done check and the decision log are files. A summary cannot change them.
- After each compaction, a hook tells Claude that the run is open, names the done check and asks it to load the skill again.
- The gates read the check from disk, so they work the same after a compaction.
- `/multi-agent-loop:pause` writes a note with the goal, what was checked, what is still unchecked and the next step. A new session can continue from that note with a clean context.

Claude Code compacts by itself, and you do not need to do it by hand during a run. Between two unrelated jobs, use `/clear`. It costs nothing, while `/compact` must first read the whole conversation.

### How to spend less

- Lower the effort before you change the model. `/multi-agent-loop:setup small` lowers each role by one step.
- Compare the cost of a finished task, with its retries, and not of one request.
- Remember that each model has its own prompt cache. A mixed team does not share cached context.
- Send bulk prompts through a [batch](#batch-processing). It is billed to your Claude API account, not to a Claude subscription.

## Batch processing

Batches are a side option, separate from the loop. Use one when you have many prompts that do not need an agent at all, such as labels for 5,000 support tickets. Each prompt stands alone, all its input fits in the prompt, and you can wait up to 24 hours.

For those jobs, the plugin uses Claude's [Message Batches API](https://platform.claude.com/docs/en/build-with-claude/batch-processing), which costs half the standard price.

<details>
<summary><b>API limits and prices</b></summary>

Anthropic's documentation gave these facts on 2026-12-19:

- A batch holds up to 100,000 requests or 256 MB, whichever comes first.
- Most batches finish in less than 1 hour. Requests that have not run after 24 hours expire, and you do not pay for them.
- Results can come back in any order. The `custom_id` of each request matches an answer to its input.
- You can download the results for 29 days. Batches are not covered by zero data retention, so think before you send personal data.
- The batch discount and prompt caching work together, but a cache hit is not guaranteed.

| Model | Standard price, input / output | Batch price, input / output |
|---|---|---|
| Fable 5.2 | $8 / $40 | $4 / $20 |
| Opus 5.5 | $4 / $20 | $2 / $10 |
| Sonnet 5.5 | $2 / $10 | $1 / $5 |
| Haiku 5.5, prompts up to 100,000 tokens | $0.10 / $0.50 | $0.05 / $0.25 |

Prices are in US dollars for 1 million tokens. Check the [current prices](https://platform.claude.com/docs/en/about-claude/pricing) before a large job.

</details>

<details>
<summary><b>How the plugin runs a batch</b></summary>

Ask for the job, or type `/multi-agent-loop:batch`. Claude writes one request on each line of a file, then uses the `mal-batch` tool:

1. **Plan.** The tool checks each request and works out the cost. It sends nothing.
2. **Approve.** Claude shows you the number of requests, the model, the highest cost and the data that will leave your machine.
3. **Submit.** The tool needs a cost limit, and refuses a batch that could cost more. It also leaves a receipt next to the file, so a repeated command does not pay twice.
4. **Collect.** The tool lists each request that failed, expired, was refused or was cut off. A batch with gaps does not count as complete.

This is the real output for 1,000 short test prompts to Haiku 5.5, with a limit set too low on purpose:

```
mal-batch submit requests.jsonl --max-cost-usd 0.10
  requests=1000 claude-haiku-5-5=1000
  estimate=US$0.1605 ceiling=US$0.2315
  not submitted: the ceiling is over --max-cost-usd 0.1
```

Batches need uv and a Claude API sign-in: run `ant auth login`, or set `ANTHROPIC_API_KEY`.

</details>

## Known limits

- **The secret guard reads command text.** It catches accidents. It cannot see inside `python -c` or a remote shell, and it does not stop a person who wants to bypass it. The [notes on secrets](plugins/multi-agent-loop/skills/multi-agent-loop/references/secrets.md) list what it misses.
- **A check covers what it tests.** The review step looks for what the check does not cover.
- **The gates have no real-model eval yet.** Their tests use the real Claude Code CLI with a stub model, because the eval sandbox blocks the `mal-*` tools.

## Contribute

Found a command that the guard should block, or a gate that blocked you by mistake? [Open an issue](https://github.com/JoshOsullivan-au/multi-agent-loop/issues) with the command or the output, and remove any secret first. [CONTRIBUTING](CONTRIBUTING.md) explains how to run the tests and what a change needs. The [changelog](CHANGELOG.md) lists each release.

## Credits and license

[MIT](LICENSE). The arena, swarm and interrogate patterns, and several other ideas, are adapted from [pstack](https://github.com/cursor/plugins/tree/main/pstack) by Lauren Tan. [NOTICE](NOTICE) has the details. The advice on unattended runs is based on a [talk by Lydia Hallie](https://www.youtube.com/watch?v=vlfCjWuv4es), published by AI Engineer. Neither Anthropic nor the speaker has reviewed or endorsed this plugin.
