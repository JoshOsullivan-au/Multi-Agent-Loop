---
name: arena
description: Gives the same task to several agents, judges the results against a rubric and combines the best parts. Use for a hard design, API, algorithm or piece of writing with several good answers, when the first answer is not safe to take. Not for work with one clear solution.
---

# Arena

In Codex, read [the Codex notes](../multi-agent-loop/references/codex.md) first.

An arena costs several times as much as one attempt. Use it when a wrong choice is expensive to change later.

1. **Write the task once.** Every candidate gets the same brief: goal, limits, done check and output path. Do not tell them that others are trying.
2. **Write the rubric before anyone starts.** 3 to 6 lines, each one something a reader can mark as met or not met. Keep it out of the briefs.
3. **Start 3 candidates together**, each in its own worktree or output folder. Make them differ in one thing that matters: the model, or the angle ("smallest change", "safest failure", "best for the caller"). Use the `builder` agent for code.
4. **Filter.** Run the done check on each one yourself. A candidate that fails is out, unless all fail.
5. **Judge.** Give a `multi-agent-loop:judge` the task, the rubric and the paths, labelled A, B and C with no word on who made which. Read the candidates too, and compare your scores with the judge's.
6. **Combine.** Take the best one as the base. Move at most two clearly better parts from the others into it by hand. Do not average designs.
7. **Verify** the combined result with the done check and a fresh reviewer. It is new work that no candidate tested.

Read the spread as well. When the candidates agree, take that answer and stop. When they solve different problems, the brief is unclear: fix it, or ask the human, and do not pick a winner. Say how many candidates finished.
