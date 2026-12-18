# Changelog

Dates are YYYY-MM-DD. Versions follow [Semantic Versioning](https://semver.org/).

## 1.3.0 - 2026-12-19

### Added

- Codex support. The same repository now installs in Codex with `codex plugin marketplace add`, through `.agents/plugins/marketplace.json` and `.codex-plugin/plugin.json`.
- `mal-codex-agents`: writes the five agents as Codex agent files, with the model and effort from `roles.conf`. It replaces only files that it wrote itself.
- OpenAI models for each role when the plugin runs in Codex. `roles.conf` takes OpenAI model IDs there.
- In Codex, the session start hook gives the model the store, the session and the tool folder, because Codex does not fill them in when a skill loads.
- `references/codex.md`: what works differently in Codex.

### Known limits

- Codex has no TaskCompleted event, so the task gate does not run there.
- The plugin has no root `plugin.json`, the newer manifest location. Codex 0.164.0 does not load the hooks of a plugin that has one.
- The automatic Codex tests use the real Codex CLI with a stub model. The loop, the secret guard and the Stop gate also ran by hand with GPT-6.3 Astra and GPT-6.2 Sol. No eval has run with an OpenAI model yet.
- Codex 0.179.0 asks for a new hook review after each update of the plugin.

## 1.2.0 - 2026-12-19

### Added

- Work in stages: the skill now says how to run steps that follow each other. The check of one stage must pass before the next stage starts.
- Trigger evals: `fires-on-ordered-steps` (the skill must start) and `quiet-on-short-chain` (the skill must not start).

### Changed

- The skill, the README and the plugin description name multi-step, multi-agent work as the main use. Before, the skill told Claude to use one session whenever the parts depend on each other. Now this applies only when each step needs the full context of the one before.

### Known limits

- The trigger evals ran for this version. The full-loop evals did not, and no eval yet runs work in stages from start to end.

## 1.1.0 - 2026-12-19

### Added

- `references/unattended.md`: how to prepare a run that works for hours without a human. It covers instructions, safety, proof, pull requests and what to hand over next. It is based on the talk [Rethinking Claude Code Best Practices](https://www.youtube.com/watch?v=vlfCjWuv4es) by Lydia Hallie, checked against the Claude Code docs.
- The example deny rules now also stop `git reset --hard` and a forced push.

### Changed

- A done check must tell the goal apart from a wrong result that looks finished.
- Briefs state rules plainly and leave out what the worker can see in the code.

### Known limits

- The TaskCompleted gate needs Claude Code's task tools. Claude 5 models do not have them by default in a local session. Start Claude Code with `CLAUDE_CODE_ENABLE_TODO_TOOLS=1` to use the gate. The skill, the model notes and the README now say this.
- The evals were not repeated for this version.

## 1.0.1 - 2026-12-19

### Added

- Full-loop evals: `loop-two-fixes` (two independent bugs, one builder each) and `fix-loop-unknown-cause` (one fault with an unnamed cause). They grade the work on a real model: a green suite run by the main session, a required fresh reviewer, the final fix, and unchanged test and data files.
- Trigger evals with natural prompts: `fires-on-two-fixes` (the skill must start) and `quiet-on-one-line-fault` (the skill must not start).

### Changed

- The skill now starts when work splits into two or more independent tasks, also when only the run is planned, and before two or more agents start for one request. Before, it did not start in 0 of 4 runs of `fires-on-two-fixes`.
- Step 8 makes the fresh review required, also when every check is green. Before, the main loop skipped the reviewer in 6 of 6 runs.

### Known limits

- The `mal-*` tools and the gates are tested with the real CLI and a stub model, not with a real model. The eval sandbox blocks the `mal-*` tools, so the evals do not open a run.

## 1.0.0 - 2026-12-18

First public release. It replaces a private 0.1 version that was tied to one person's setup.

### Added

- Patterns adapted from pstack: `arena`, `swarm` and `interrogate`, a decision log (`mal-log`), and a model and effort file for each role (`mal-roles`, `setup`). See [NOTICE](NOTICE).
- `batch` and `mal-batch`: the Message Batches API with an offline check, a required cost limit and a receipt that stops a repeated submit.
- `pause`: a run can wait for a human, and another session can take it over.
- `judge` agent, and the `review-panel` workflow.
- The secret guard knows 11 secret tools in place of one, and also `.env` files.
- Plugin options: switch the secret guard off, and set the time limit of the done check.

### Changed

- Models: Fable 5.2, Opus 5.5, Sonnet 5.5 and Haiku 5.5, by alias.
- Six `mal-*` skills became `start`, `verify` (with rerun), `learn` (with anneal), `pause` and `end`. Claude can now load them itself.
- `mal-run-marker` is now `mal-run`.
- Dates are ISO (YYYY-MM-DD) everywhere.

### Fixed

- The TaskCompleted hook ran the check of the whole run for every task, so the first finished task could never close. It now runs only a check recorded for that task.
- The Stop gate blocked a session that was only waiting for its own background agents.
- The report gate missed reports that an agent sends with the `SubagentHandback` tool.
- A Perl without `JSON::PP` made the secret guard block every Bash command.
