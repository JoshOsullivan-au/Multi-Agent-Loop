---
name: interrogate
description: Has several fresh agents try to break a change and keeps only the faults that a rerun proves. Use before a risky merge or release, such as changes to auth, payments, data migration, parsers, concurrency or security checks.
---

# Interrogate

In Codex, read [the Codex notes](../multi-agent-loop/references/codex.md) first.

1. **Set the target:** the diff or commit, and the intent in one paragraph. A finding is a gap between the two, so a vague intent gives vague findings.
2. **Choose the angles.** One agent for each: correctness; what worked before and may not now; checks that pass when the code is wrong; and one for the domain, such as security or data loss.
3. **Start a `multi-agent-loop:reviewer` for each angle**, with fresh context. Give it the target, the intent and its angle. Do not give it your opinion or another reviewer's findings.
4. **Every finding needs a run:** title, file and line, exact command, output, and the output that the intent requires.
5. **Rerun each command yourself.** Drop what does not reproduce, and count what you dropped.
6. **Merge by cause.** Five symptoms of one fault are one finding.
7. **Fix in order of severity.** Each one becomes a check that fails first. Then search the whole change for the same pattern.
8. **Go again** with new reviewers after fixes to a guard, parser or migration. Their brief has the old failing cases, then the new code. Stop when a round gives no high finding.

Report confirmed, dropped and fixed counts, the angles covered, and anything not tried. No findings is a good result when the report says what was tried.

In Claude Code, the plugin also has this as a workflow, `/multi-agent-loop:review-panel`, for when the user asks for a workflow run. It takes `{"target": "...", "intent": "..."}` and returns `confirmed`, `unverified` and `refuted`.
