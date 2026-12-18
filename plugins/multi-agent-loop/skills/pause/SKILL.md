---
name: pause
description: Pauses a multi-agent-loop run with a resume note, or takes a paused run over in this or a new session. Use when a run must wait for the human, when the session has to end before the work is done, or to continue earlier work.
argument-hint: "[resume]"
---

# Pause or resume a run

Store: `${CLAUDE_PLUGIN_DATA}`. Session: `${CLAUDE_SESSION_ID}`. Bash commands do not get these variables, so write out the values as shown here. In Codex the two names above are not filled in: take the store, the session and the tool folder from the `multi-agent-loop values` lines at the start of the session. If a tool says `state folder not writable`, run it again outside the sandbox.

Request: $ARGUMENTS

## Pause

1. Stop or wait for the agents that are running.
2. Keep the work safe: commit it on its branch with a `wip:` message if the user lets you commit, or say that it is not committed.
3. Write a note in the project, outside the parts that git tracks or where the user wants it, with: the goal in the user's words; what is done; what is verified, with the command and its output; what is only claimed; the next step; the files that matter; traps found; and what the human must do.
4. `mal-run pause "${CLAUDE_PLUGIN_DATA}" "${CLAUDE_SESSION_ID}" <note-file>`
   The Stop gate now lets the session end. Tell the user where the note is and what is open.

A pause is for work that has to wait. It is not a way around a check that fails.

## Resume

1. `mal-run status "${CLAUDE_PLUGIN_DATA}"` lists the open runs. A new session in the same folder is told about a paused run when it starts.
2. In the same session: `mal-run resume "${CLAUDE_PLUGIN_DATA}" "${CLAUDE_SESSION_ID}"`
   From another session: add `--from <old-session>`. The run moves here with its check and its log.
3. Read the note. Treat what it says as claims: run the check, and look at the branch and the files, before you build on them.
4. Go on with the next step.
