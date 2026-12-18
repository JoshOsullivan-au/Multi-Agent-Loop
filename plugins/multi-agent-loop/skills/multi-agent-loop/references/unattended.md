# A run that works alone

Read this before a run that goes on for hours, or that nobody watches. It is based on [Rethinking Claude Code Best Practices](https://www.youtube.com/watch?v=vlfCjWuv4es), a talk by Lydia Hallie of the Claude Code team (2026-11-11). The details were checked against the Claude Code docs on 2026-12-19. The wording is ours.

When the human steps back from a job, something else must take it over: the model, the harness or the environment.

## Instructions

- Keep in CLAUDE.md and in briefs only what Claude cannot learn from the code, such as an outside client that still needs an old module.
- State rules plainly. Capitals and "IMPORTANT" can send a current model off track and cost extra tool calls.
- After a model upgrade, tell the user about `/doctor prompt-audit`. It lists instructions that the new model no longer needs, and changes nothing until asked.

## Safety: can we take it back?

Ask this for each action that can go wrong once. If the answer is yes, leave it to the model. If it is no, use a control that does not depend on the model.

| Risk | Control | What it does not cover |
|---|---|---|
| A known command or file, such as `git reset --hard` or `.env` | [Deny rule](https://code.claude.com/docs/en/permissions). It is checked before auto mode | The same command written another way |
| Code that a permitted command runs, such as a dependency during `npm test` | [Sandbox](https://code.claude.com/docs/en/sandboxing), with its own rules for SSH keys and other credentials | Claude's file tools, MCP servers and hooks. By default it can still read most files |
| Anything on this machine | [Cloud session](https://code.claude.com/docs/en/claude-code-on-the-web): a fresh copy of the repository, with keys added as network secrets | What leaves the machine: a push, or a message through a connector |

- `settings/deny-rules.json` in this plugin is an example. Commit the rules to the repository, so that a cloud session gets them too.
- If auto mode keeps blocking a safe action, the user can name the trusted repositories, buckets and domains in the [`autoMode` settings](https://code.claude.com/docs/en/auto-mode-config). Do not change these settings yourself.

## Proof: which wrong result looks right?

Before the work starts, list two or three wrong results that would look finished. Example: "move sign-in to the new API" can leave the old API in use, move only new sign-ins, or sign out every user. Write the check that tells these apart from the goal. Here, a user who was signed in before the change must still be signed in after it.

- Split the work at points that give a pass or a fail: a test, a build, a screenshot.
- Show the real output of each check. The human reads the checks, not each changed file.
- A project hook can run the linter after each edit (PostToolUse). To send Claude back, a hook must exit with 2. Most test tools exit with 1, which does not block.

## Pull requests

- CI runs the same checks on each pull request, whatever the session did. Before the run, make sure that CI catches the faults that matter.
- An agent that did not write the change reviews it. Other agents then confirm each finding, as in `multi-agent-loop:interrogate`.
- Match human review to the risk. One example: none for a small docs edit with green checks, one reviewer for a product change, two for a risky change. The human decides this, and also whether a pull request can merge itself.

## After the run

Look for each place where the run stopped and waited for a human. That is the next thing to hand over. Record it as a lesson.
