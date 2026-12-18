---
name: end
description: Closes a multi-agent-loop run after its done check passes and its lessons are recorded. Use when the work of a run is finished or the human stops it.
---

# End a run

Store: `${CLAUDE_PLUGIN_DATA}`. Session: `${CLAUDE_SESSION_ID}`. Bash commands do not get these variables, so write out the values as shown here. In Codex the two names above are not filled in: take the store, the session and the tool folder from the `multi-agent-loop values` lines at the start of the session. If a tool says `state folder not writable`, run it again outside the sandbox.

1. Run the done check yourself one last time with `mal-rerun -- <check>`.
2. Audit the log, if the run kept one: `mal-log audit "${CLAUDE_PLUGIN_DATA}" "${CLAUDE_SESSION_ID}"`. Close or explain each row that it prints.
3. Record the lessons with `multi-agent-loop:learn`.
4. Close: `mal-run end "${CLAUDE_PLUGIN_DATA}" "${CLAUDE_SESSION_ID}"`
   It refuses when the lessons file has no entry from this run. If the run really taught nothing, or the human stopped it, add `--no-lessons "<reason>"`.
5. Report: what works now and the check output that shows it; what is not verified; decisions you made for the user; what they must do next. Do not call the work done when the check fails.
