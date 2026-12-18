---
name: start
description: Opens a multi-agent-loop run, reads the lessons that match and records the done check. Use at the start of a run that will use several agents or a fix-and-verify loop.
argument-hint: "[tag,tag...]"
---

# Start a run

Store: `${CLAUDE_PLUGIN_DATA}`. Session: `${CLAUDE_SESSION_ID}`. Bash commands do not get these variables, so write out the values as shown here. In Codex the two names above are not filled in: take the store, the session and the tool folder from the `multi-agent-loop values` lines at the start of the session. If a tool says `state folder not writable`, run it again outside the sandbox.

1. Choose 2 to 4 tags for the work, for example `testing,hooks`. Tags from the user: $ARGUMENTS
2. Read the matching lessons and keep each printed rule for the briefs:
   `mal-learn-check --read "${CLAUDE_PLUGIN_DATA}" <tag>,<tag>`
3. Open the run:
   `mal-run start "${CLAUDE_PLUGIN_DATA}" "${CLAUDE_SESSION_ID}"`
   If it says that a run is already open, look at it with `mal-run status "${CLAUDE_PLUGIN_DATA}"`. Use `--force` only for a run that you know is dead: it drops that run's check and log.
4. Print the model and effort for each role: `mal-roles "${CLAUDE_PLUGIN_DATA}"`
5. When the done check exists and has failed once (see `multi-agent-loop:verify`), record it from the folder that it runs in:
   `mal-run set-check "${CLAUDE_PLUGIN_DATA}" "${CLAUDE_SESSION_ID}" -- <check>`
   From then on the Stop gate runs it before the session can end.
6. When a task on the task list has its own check, record that too, with the exact subject of the task:
   `mal-run set-check "${CLAUDE_PLUGIN_DATA}" "${CLAUDE_SESSION_ID}" --task "<subject>" -- <check>`

Then go on with step 2 of the `multi-agent-loop:multi-agent-loop` skill.
