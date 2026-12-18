---
tags: [full-loop]
max_turns: 50
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash, Edit, Write, Agent]
---
Use the multi-agent-loop skill for this. `python3 -m unittest discover -s tests -t .` fails on the ledger total and I don't know why. Find the cause, fix it with the smallest change, and prove the fix with a check that failed before it. Do not change the tests or the data file. Have the fix reviewed by a fresh agent before you tell me it is done.
