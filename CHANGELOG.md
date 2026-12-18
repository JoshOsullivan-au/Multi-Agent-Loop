# Changelog

Dates are YYYY-MM-DD. Versions follow [Semantic Versioning](https://semver.org/).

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
