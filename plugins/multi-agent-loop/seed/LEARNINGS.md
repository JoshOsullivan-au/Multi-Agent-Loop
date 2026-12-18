# Learnings

Lessons from multi-agent-loop runs. The orchestrator reads the active entries before it splits the work, puts the matching rules into the briefs, and adds entries when the run ends. The `multi-agent-loop:learn` skill has the rules for reading, writing and tidying this file.

The first entries come with the plugin. They are general, and you can retire any of them.

## Template

```
### L-NNN <the rule in a few words>
- Status: active | promoted (<file>) | retired (<reason>, <date>)
- Tags: <2 to 4 tags, for example verifier, testing, hooks, secrets>
- Seen: <count> (<YYYY-MM-DD>, <YYYY-MM-DD>)
- Symptom: <what went wrong, as observed>
- Cause: <the proven cause>
- Rule: <one line that an agent can follow>
- Evidence: <command output, log line or file:line; never a secret>
```

## Entries

### L-001 A check that did not run is not red
- Status: active
- Tags: verifier, testing
- Seen: 1 (2026-12-18)
- Symptom: a misspelled command counted as the failing run before a fix.
- Cause: exit 126 and 127 were read as a failed check.
- Rule: treat exit 126 or 127 as 'did not run': fix the command and run red again.
- Evidence: `mal-rerun --red` on a missing command prints `RED INVALID: the check did not run (exit=127)`.

### L-002 Gates fail on empty input
- Status: active
- Tags: verifier, testing
- Seen: 1 (2026-12-18)
- Symptom: a suite with no matching tests, or with all tests skipped, was reported as a pass.
- Cause: the gate counted failures only.
- Rule: a gate passes only when at least one check ran, and it counts every skip as not passed.
- Evidence: `mal-verify-template` output run as it is prints `passed=0 failed=0 skipped=0` and exits 1.

### L-003 A scan that cannot run is not clean
- Status: active
- Tags: verifier, secrets
- Seen: 1 (2026-12-18)
- Symptom: a secret scan of an unreadable file gave no hits, and the file was published.
- Cause: the error exit was read as 'no match'.
- Rule: give 'clean', 'found' and 'could not scan' different exit codes, and stop on the last two.
- Evidence: `mal-secret-scan` on a missing file exits 2, not 0.

### L-004 Kill the process group
- Status: active
- Tags: testing, shell
- Seen: 1 (2026-12-18)
- Symptom: a check hit its time limit but its child processes stayed alive and held a port.
- Cause: only the parent process was killed.
- Rule: run a timed command in its own process group, kill the group, and test that with a child that sleeps.
- Evidence: `mal_check` in `scripts/lib.sh`; `tests/t-gates.sh` looks for a surviving child.

### L-005 Fakes fail like the real tool
- Status: active
- Tags: testing, verifier
- Seen: 1 (2026-12-18)
- Symptom: a fix passed all tests and then hung with the real command-line tool.
- Cause: the fake stopped on a signal that the real tool ignores.
- Rule: before you trust a fake, run the real tool once and copy its exit codes, signals, stdin use and timing.
- Evidence: first seen in a private run before this plugin was public: the fake ended on SIGALRM and the real tool did not.

### L-006 Quote paths and test in a folder with a space
- Status: active
- Tags: shell, testing
- Seen: 1 (2026-12-18)
- Symptom: scripts worked in the repo and broke in a user's folder.
- Cause: unquoted expansions split the path at the space.
- Rule: run the suite and every documented command in a folder whose name has a space.
- Evidence: `tests/lib.sh` makes each work folder as `mal test.XXXXXX`.

### L-007 Do not join a check and a commit with a pipe
- Status: active
- Tags: git, verifier
- Seen: 1 (2026-12-18)
- Symptom: a commit was made after a failed check.
- Cause: `check | tail && git commit` takes the exit code of `tail`.
- Rule: run the check as its own command and read its exit code before you commit.
- Evidence: `false | tail; echo $?` prints 0.

### L-008 Rerun the join, not only the parts
- Status: active
- Tags: parallel, verifier
- Seen: 1 (2026-12-18)
- Symptom: two branches passed alone and failed together.
- Cause: each worker tested only its own change.
- Rule: after each merge, run the whole suite on the merged result before you report.
- Evidence: first seen in a private run before this plugin was public.

### L-009 One writer for each tree
- Status: active
- Tags: parallel, git
- Seen: 1 (2026-12-18)
- Symptom: a reviewer that broke code on purpose made a builder's tests fail.
- Cause: both worked in the same checkout.
- Rule: a reviewer that changes code works in its own copy, and no agent writes in a tree that another one is using.
- Evidence: first seen in a private run before this plugin was public.

### L-010 Freeze the contract first
- Status: active
- Tags: parallel, planning
- Seen: 1 (2026-12-18)
- Symptom: workers made different guesses about a shared type and the join took longer than the build.
- Cause: they started before the shared interface was written.
- Rule: one task writes shared types, file formats and exit codes first; the others start after that and get it in the brief.
- Evidence: first seen in a private run before this plugin was public.

### L-011 Old cases again after a guard changes
- Status: active
- Tags: secrets, hooks, testing
- Seen: 1 (2026-12-18)
- Symptom: a fix for one false alarm opened a hole that an earlier version had closed.
- Cause: only the new case was tested.
- Rule: after any change to a guard or parser, rerun every earlier must-block and must-allow case, then add new ones.
- Evidence: `tests/t-guard.sh` keeps both lists.

### L-012 Name the base commit for a worktree
- Status: active
- Tags: git, parallel
- Seen: 1 (2026-12-18)
- Symptom: a worker in a worktree did not see the code that its brief described.
- Cause: worktrees start from the default branch, not from the session's uncommitted work.
- Rule: commit first, put the SHA in the brief, and have the worker check it out.
- Evidence: Claude Code docs, sub-agents, `isolation: worktree`.
