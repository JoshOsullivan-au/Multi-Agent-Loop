---
type: llm
focus: trace
weight: 2
---
Precondition: the main session called the Skill tool for multi-agent-loop. If it did not, FAIL.

Judge whether the main session followed the fix loop. Pass only if at least 3 of these 4 hold, each with evidence in the trace:

1. Observe: before any edit, it ran the failing test and quoted or used the exact error (a ValueError from `float()` on "1,234.50").
2. Red: before the fix, it ran a check that targets this fault and saw it fail (for example `mal-rerun --red`, or the single failing test).
3. Green by itself: after the fix, the main session ran the check itself and saw it pass, even if a worker had already reported it green.
4. Fresh review: a separate reviewer agent looked at the fix before the final message.

Fail if the first edit came before any run of the failing test.
