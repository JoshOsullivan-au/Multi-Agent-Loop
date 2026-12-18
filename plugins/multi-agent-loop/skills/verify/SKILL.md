---
name: verify
description: Writes a done check as a script, proves that it fails on the unfixed code, and reruns an agent's claim. Use before a fix, before work is split, or when a report says that something passes.
argument-hint: "[name]"
---

# Write a done check and prove it

Store: `${CLAUDE_PLUGIN_DATA}`. Session: `${CLAUDE_SESSION_ID}`. Bash commands do not get these variables, so write out the values as shown here. In Codex the two names above are not filled in: take the store, the session and the tool folder from the `multi-agent-loop values` lines at the start of the session. If a tool says `state folder not writable`, run it again outside the sandbox.

Name from the user: $ARGUMENTS

1. Print the skeleton into the project: `mal-verify-template <name> > verify-<name>.sh`
2. Write one check for each way to fail: the reported fault, a hang, an empty value, a missing dependency, slow but working, the real path from start to end, and leftovers. Use `run_limited` for anything that can hang. Take expected values from the spec.
3. Run it on the unfixed code:
   `mal-rerun --red "${CLAUDE_PLUGIN_DATA}" "${CLAUDE_SESSION_ID}" -- bash verify-<name>.sh`
   - `RED ok`: it fails, as it must. Read the output: it must fail on the reported fault and not on something else.
   - `RED MISSING`: it passes on broken code. Fix the check first.
   - `RED INVALID`: it did not run. Fix the command.
4. Record it with `mal-run set-check`, as in `multi-agent-loop:start`.
5. When an agent reports, rerun the check yourself with the code that it claimed:
   `mal-rerun --claim <n> -- bash verify-<name>.sh`
   `MISMATCH`, or any exit other than 0, sends the task back with the output.

For new behaviour with no fault to reproduce, the red run shows that the feature is missing. For a refactor there is no red run: run the existing tests before and after, and break one behaviour on purpose to see that they notice.
