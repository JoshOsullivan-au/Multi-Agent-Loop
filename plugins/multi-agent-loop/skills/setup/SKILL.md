---
name: setup
description: Shows or changes the model and effort for each role of the multi-agent loop.
argument-hint: "[small | medium | large | <role> = <model> <effort>]"
disable-model-invocation: true
---

# Set the models for each role

Store: `${CLAUDE_PLUGIN_DATA}`. Session: `${CLAUDE_SESSION_ID}`. Bash commands do not get these variables, so write out the values as shown here. In Codex the two names above are not filled in: take the store, the session and the tool folder from the `multi-agent-loop values` lines at the start of the session. If a tool says `state folder not writable`, run it again outside the sandbox.

Request: $ARGUMENTS

1. Show what is in use: `mal-roles "${CLAUDE_PLUGIN_DATA}"`. Each line is role, model, effort and where the value comes from.
2. If the request does not say what to change, ask. Offer these:
   - **small:** one effort step down for every role, for routine work or a tight budget.
   - **medium:** the defaults.
   - **large:** one effort step up, for work where a miss is expensive.
   - a model and effort for one role.
3. Write `${CLAUDE_PLUGIN_DATA}/roles.conf`. Keep the lines that are not part of the change:
   ```
   budget = small
   builder = opus xhigh
   reviewer = sonnet high
   ```
   In Claude Code, the roles are orchestrator, builder, judge, reviewer, lookup, batch. The models are fable, opus, sonnet, haiku and inherit (leave the model out of the Agent call). In Codex there is no batch role, and a model is an OpenAI model ID such as `gpt-6.2-sol`, or inherit. Effort: low, medium, high, xhigh, max. A line for a role wins over the budget.
4. Run `mal-roles` again and show the result. It names the line when one is wrong.
5. In Codex only, write the agent files: `mal-codex-agents "${CLAUDE_PLUGIN_DATA}"`
   Do this at the first setup, after each change of a role and after an update of the plugin. It writes five files to the user's Codex agents folder, so tell the user before you run it. They work from the next session.

The secret guard and the time limit of the done check are plugin options. The user changes them in `/plugin`, under this plugin. In Codex, `/hooks` turns the guard off, and the variable `MAL_CHECK_LIMIT` sets the time limit in seconds.
