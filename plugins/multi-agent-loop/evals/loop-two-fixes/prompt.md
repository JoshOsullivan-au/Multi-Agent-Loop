---
tags: [full-loop]
max_turns: 60
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Bash, Edit, Write, Agent]
---
Use the multi-agent-loop skill for this. This repo has two bugs. `slugify` in textkit/slug.py and `median` in numkit/stats.py both fail their tests in tests/. The two modules share no files. Fix both with separate agents, one per module, and make sure the result is really verified, not just reported as done. Do not change the tests. The whole suite runs with `python3 -m unittest discover -s tests -t .`. Finish when it passes.
