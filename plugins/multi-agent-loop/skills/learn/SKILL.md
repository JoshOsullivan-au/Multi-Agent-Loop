---
name: learn
description: Reads, writes and tidies the lessons of the multi-agent loop. Use at the end of a run, when the same mistake happens again, or when the lessons file is long or has duplicates.
argument-hint: "read <tags> | write [report-file] | anneal"
---

# Lessons

Store: `${CLAUDE_PLUGIN_DATA}`. Session: `${CLAUDE_SESSION_ID}`. Bash commands do not get these variables, so write out the values as shown here. In Codex the two names above are not filled in: take the store, the session and the tool folder from the `multi-agent-loop values` lines at the start of the session. If a tool says `state folder not writable`, run it again outside the sandbox.

Lessons file: `${CLAUDE_PLUGIN_DATA}/LEARNINGS.md`. Only the orchestrator writes it, with the Edit tool. Workers send `Lesson:` lines in their reports.

Request: $ARGUMENTS

## read

`mal-learn-check --read "${CLAUDE_PLUGIN_DATA}" <tag>,<tag>` prints the rule of each active entry with one of the tags.

## write

1. Collect: each task that was sent back, each surprise failure, each step that needed the human, and the `Lesson:` lines of the reports. `mal-lessons-extract <report-file>` pulls those out and rejects lines with no evidence.
2. Keep only what will still hold in six months and changes what an agent does. Drop the rest.
3. First look for a stronger place than a lesson. In this order: a design that makes the mistake impossible, a type, a lint rule or check, a test, then a lesson. Prove that the new check fails on the real mistake.
4. Write each entry to a temporary file, with the template at the top of the lessons file, then run `mal-learn-check "${CLAUDE_PLUGIN_DATA}" <entry-file>`. It prints the entry with the next free ID, or a DUPLICATE with the change to make to the entry that exists. It refuses text that looks like a secret.
5. Apply the result with the Edit tool.

## anneal

Do this when `mal-anneal-plan "${CLAUDE_PLUGIN_DATA}"` prints a plan: a rule was seen twice, there are more than 15 active entries, or two entries have the same ID.

1. Back up: `mal-anneal-plan --backup "${CLAUDE_PLUGIN_DATA}"`. Keep the path that it prints.
2. Apply each line with the Edit tool:
   - **renumber:** give the later entry the new ID.
   - **merge:** keep the oldest ID, add up `Seen`, and set the others to `retired (merged into L-NNN, <date>)`.
   - **promote:** a rule that keeps coming back belongs where every session sees it, such as the project's CLAUDE.md, a rule file or a hook. Propose the exact text to the human. After they agree and it is in place, set the entry to `promoted (<file>)`.
   - **retire:** when a run proves a rule wrong, or its cause is gone, set it to `retired (<reason>, <date>)`.
3. Run the plan again. The lines that you applied are gone.

Never edit the installed copy of this plugin: an update replaces it.
