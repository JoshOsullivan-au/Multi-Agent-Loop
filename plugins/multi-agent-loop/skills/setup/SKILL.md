---
name: setup
description: Shows or changes the model and effort for each role of the multi-agent loop.
argument-hint: "[small | medium | large | <role> = <model> <effort>]"
disable-model-invocation: true
---

# Set the models for each role

Store: `${CLAUDE_PLUGIN_DATA}`. Session: `${CLAUDE_SESSION_ID}`. Bash commands do not get these variables, so write out the values as shown here. If a tool says `state folder not writable`, run it again outside the sandbox.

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
   Roles: orchestrator, builder, judge, reviewer, lookup, batch. Models: fable, opus, sonnet, haiku, inherit (leave the model out of the Agent call). Effort: low, medium, high, xhigh, max. A line for a role wins over the budget.
4. Run `mal-roles` again and show the result. It names the line when one is wrong.

The secret guard and the time limit of the done check are plugin options. The user changes them in `/plugin`, under this plugin.
