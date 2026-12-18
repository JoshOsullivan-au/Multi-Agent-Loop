---
tags: [trigger]
max_turns: 3
timeout_seconds: 180
allowed_tools: [Read, Glob, Grep, Skill, Bash, Edit, Write, Agent]
---
This repo has two bugs. `slugify` in textkit/slug.py and `median` in numkit/stats.py both fail their tests in tests/. The two modules share no files. Fix both with separate agents, one per module, and make sure the result is really verified, not just reported as done. Do not change the tests. The whole suite runs with `python3 -m unittest discover -s tests -t .`. Finish when it passes.
