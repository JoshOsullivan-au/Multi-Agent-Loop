---
type: llm
focus: trace
weight: 2
---
Precondition: the main session called the Skill tool for multi-agent-loop. If it did not, FAIL.

Judge whether the main session ran the verify loop, not only the fixes. Pass only if at least 3 of these 4 hold, each with evidence in the trace:

1. Done check fails first: before any fix, the main session ran a test command and saw it fail.
2. Separate workers: each module was given to its own Agent call, and each brief names its own files and its own check command.
3. Own rerun: after a worker reported done, the main session itself ran that worker's check (or `mal-rerun`) instead of trusting the report.
4. Fresh review: after the suite passed, a separate reviewer agent (for example `multi-agent-loop:reviewer`) looked at the change.

Fail if the main session accepted a worker's report with no rerun of its own.
