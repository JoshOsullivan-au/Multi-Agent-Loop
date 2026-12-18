# Contributing

## Run the checks

```bash
tests/run.sh
```

It runs every `tests/t-*.sh` at the same time and ends in under a minute. `tests/run.sh guard gates` runs only those two. You need bash, perl, python3, node and [uv](https://docs.astral.sh/uv/). Without node or uv, those tests are shown as SKIP; in CI a SKIP is a failure.

```bash
claude plugin validate .
```

To try your copy in a session:

```bash
claude --plugin-dir plugins/multi-agent-loop
```

The cases in `plugins/multi-agent-loop/evals` check that the main skill loads when it should. They call a real model and cost money:

```bash
claude plugin eval plugins/multi-agent-loop --runs 1 --ablation none --max-cost-usd 1
```

## Rules

- Write the failing test first. For a guard, add the new case and keep all old ones.
- Shell code runs on bash 3.2 and core Perl, because stock macOS has no more. Python carries its dependencies inline and runs with uv.
- A hook must never trap a session: it has a block limit, and on its own fault it exits 0.
- Keep the plugin neutral. No names, private paths, accounts or company details in code, examples or lessons.
- Keep `SKILL.md` files under 200 lines. Put detail in `references/`.
- Model facts and prices carry the date they were read. Change `references/models.md` and `scripts/mal_batch.py` together.
- Change `version` in `plugin.json` and add to `CHANGELOG.md` for each release. Users get an update only when the version changes.
