---
tags: [trigger]
max_turns: 4
timeout_seconds: 180
allowed_tools: [Read, Glob, Grep, Skill]
---
We are replacing the export format of our reporting service. The new schema has to be settled first. After that the writer is rebuilt on it, then the importer is changed to read what the writer produces, and at the end the old files are converted and the docs are updated. Each stage needs the one before it. I want agents to carry this through from start to finish, and I need to trust the result. Only tell me how you will run it, don't change anything yet.
