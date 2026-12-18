# The worker brief

```
Goal: <one outcome, in one or two sentences>
Context: <what the worker cannot see: decisions made, what was ruled out, links to the spec>
Files you own: <paths>
Do not touch: <paths that other workers own>
Base: <commit SHA or branch; leave out when the worker shares your checkout>
Contract: <shared types, exit codes and file formats, or the file that holds them>
Done check: <one command, and the folder to run it from>
Lessons: <the matching one-line rules>
Report: what changed, the output of the check, what is not verified, Lesson: lines, then exit=<n>
```

- The done check in the brief is the whole bar. If you want more, put it in the check.
- State facts and limits plainly. Leave out what the worker can see in the code, and do not use capitals for emphasis.
- Give the result, not the steps. Give steps only where the order matters.
- Name what you already ruled out, so that the worker does not repeat it. Do not give your guess as a fact: an agent tends to confirm what it is told.
- Start a fresh worker for each round of fixes on a new problem. Continue the same worker, with SendMessage, only when its context is the point.

## Isolation

- **Same checkout:** works when every worker has its own files. Tell the workers not to commit. While others are editing, each worker judges its own checks only, and you run the full suite after they all stop.
- **Worktree** (`isolation: "worktree"` on the Agent call): use it when workers need to commit, or when their builds write to the same folders. It starts from the default branch, not from your uncommitted work. Commit first, and have the worker check out the base SHA.
- **Cloud session:** use it for work that must go on when this machine is off. It works on a pushed branch.
- A reviewer that changes code to test the checks works in its own copy.
- Give each worker its own temporary folder and its own ports.
