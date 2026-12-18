---
name: swarm
description: Splits a wide job over many agents with a fixed rule for choosing or joining the results. Use for a search over many places, a race between hypotheses, or the same change in many files. Not for parts that depend on each other.
---

# Swarm

In Codex, read [the Codex notes](../multi-agent-loop/references/codex.md) first.

Decide these before you start any agent, and write them down with `mal-log`:

- **Done:** what the joined result must show.
- **Shape:** *partition* (each agent takes a different slice), *race* (each agent takes a different idea for the same goal), or both.
- **Rule:** *all* (every slice must report), *first pass* (stop when one is proven), or *best of* (a number that you can measure, and how).

Then:

1. **List the slices with a command**, not from memory, and count them. The count is what you check at the end.
2. **Group them** so that each agent has enough to do. Ten agents with ten files each beat a hundred with one. For prompts that need no tools, use `multi-agent-loop:batch` instead.
3. **Brief** each agent with its slice, the method, the exact commit, its own output path, and this report form: `PASS`, `ISSUES` or `BLOCKED`, the items covered, and the evidence. Use `lookup` for search and `builder` for changes.
4. **Start them together.** Agents that change files need separate files or worktrees.
5. **Account for every slice.** An agent that died, or a report with no commit or no evidence, is started again once. After that the slice is a gap. A gap is never a pass.
6. **Check a sample yourself**: rerun at least one result from each kind of agent. If a sample is wrong, the method is wrong, so redo the group.
7. **Join and run the done check** on the whole. Report slices covered, gaps and issues as numbers.

In a race, stop the others when one is proven, and say what the losers showed: an idea that was ruled out saves the next run.

For a fixed pipeline over a long list, a [workflow script](https://code.claude.com/docs/en/workflows) does the fan-out in code. Run one only when the user asked for that scale.
