---
type: tool_used
tool: Agent
input_match: '"subagent_type"\s*:\s*"multi-agent-loop:reviewer"'
min: 1
weight: 1
---
Step 8 of the loop: after the join, a fresh multi-agent-loop:reviewer looks at the change. loop-quality can pass without it (3 of 4 points), so this grader makes the review required.
