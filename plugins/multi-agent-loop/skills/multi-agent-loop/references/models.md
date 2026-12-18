# Models, effort and cost

Read on 2026-12-18. Check the [models overview](https://platform.claude.com/docs/en/about-claude/models/overview) and [pricing](https://platform.claude.com/docs/en/about-claude/pricing) before you rely on a number.

| Role | Default | Model | US$ per 1M tokens, in / out | In a batch |
|---|---|---|---|---|
| orchestrator | `fable`, high | Fable 5.2, `claude-fable-5-2` | 8 / 40 | 4 / 20 |
| builder, judge | `opus`, high | Opus 5.5, `claude-opus-5-5` | 4 / 20 | 2 / 10 |
| reviewer | `sonnet`, medium | Sonnet 5.5, `claude-sonnet-5-5` | 2 / 10 | 1 / 5 |
| lookup, batch | `haiku`, low | Haiku 5.5, `claude-haiku-5-5` | 0.10 / 0.50 | 0.05 / 0.25 |

Haiku 5.5 costs 0.50 / 2.50 when the prompt is over 100K tokens. All four have a 1M token context window and up to 128K output tokens.

## In Codex

| Role | Default | Use in the OpenAI docs |
|---|---|---|
| orchestrator, judge | `gpt-6.3-astra`, medium | the hardest work from start to end |
| builder | `gpt-6.2-sol`, high | everyday coding |
| reviewer | `gpt-6.2-sol`, medium | everyday coding |
| lookup | `gpt-6-luna`, high | focused tasks in high volume |

The models that you can use depend on your plan and your Codex version. `/model` lists them. For a model that is not there, choose another one with `multi-agent-loop:setup`. Check the [Codex models page](https://learn.chatgpt.com/docs/models) before you rely on this table.

The rest of this page is about Claude Code.

## Change the defaults

`multi-agent-loop:setup` writes `roles.conf` in the store. `mal-roles <store>` prints the result. Pass the model and the effort on each Agent call; that wins over the agent's own file.

- The Agent call takes an alias (`fable`, `opus`, `sonnet`, `haiku`). An alias follows new releases. When the main session already runs a model of the same family, the agent gets that exact version.
- To pin one version, put the full ID in the `model` field of your own agent file.
- `CLAUDE_CODE_SUBAGENT_MODEL` sets the model for agents that name none. With `CLAUDE_CODE_SUBAGENT_MODEL_FORCE=1` it wins over everything.
- `CLAUDE_CODE_EFFORT_LEVEL` wins over every other effort setting.

## Choose

- Effort is the first thing to change, before the model. Opus 5.5 defaults to medium outside this plugin. Use high for coding with tools, and xhigh only where you measured a gain.
- Try a stronger model at lower effort before you build a chain of cheap models. Compare the cost of a finished task, not of a request: a cheap worker that comes back three times is not cheap.
- Each model has its own prompt cache, so a mixed team does not share cached context.
- Reviewers gain more from fresh context than from a bigger model. For a change where a miss is expensive, use two reviewers on different models.
- Fable 5.2, Opus 5.5 and Sonnet 5.5 refuse a forced `tool_choice` (`any` or `tool`) in the API. Use structured output.

## Claude Code settings that matter in a run

- `CLAUDE_CODE_MAX_CONCURRENT_SUBAGENTS`: agents at the same time. The default is 64 from version 2.1.349, and 20 before that. Your machine usually sets a lower limit when workers build and test.
- `CLAUDE_CODE_MAX_SUBAGENT_SPAWN_DEPTH`: agents that start agents, up to 3 layers. The builder in this plugin cannot start agents.
- `CLAUDE_CODE_ENABLE_TODO_TOOLS=1`: gives Claude 5 models the task tools in a local session. Without it, the TaskCompleted gate has nothing to act on. Set it before Claude Code starts.
- `CLAUDE_CODE_STOP_HOOK_BLOCK_CAP`: Claude Code's own limit on Stop hook blocks in a row, 8 by default. The gate here stops at 2.
