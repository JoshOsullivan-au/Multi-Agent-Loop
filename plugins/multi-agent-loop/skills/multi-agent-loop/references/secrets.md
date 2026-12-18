# Secrets in a run

A secret in a transcript cannot be taken back: rotate it. The rules below work with any secret manager.

- Read the secret inside the process that needs it: `op run`, `doppler run`, `aws-vault exec`, or your platform's own injection. The agent never needs the value.
- When a shell command needs the value, capture it: `v=$(reader ...)`. To test access, send the output to `/dev/null` and look at the exit code.
- To pass it on, use stdin: `reader | tool --password-stdin`.
- To see if a variable is set, use `[ -n "$NAME" ] && echo set`.
- Put names and paths of secrets in briefs, never values. A worker that needs a login gets the command that injects it.
- In a cloud session, use the environment's secret settings. Local files and keychains are not there.
- Give a run its own credential, with the least access that works, so that it can be revoked alone.

## What the plugin does

The secret guard blocks a Bash command when it can print a secret: secret managers with output that is not captured, `echo` of a variable named like a secret, `env | grep` for one, and tools that print a `.env` file. The reason names the rule and the safe form. It also blocks a reader inside another command, such as `curl -H "... $(reader)"`: capture the value first, then use the variable.

It reads the command text. It does not see inside `python -c`, remote shells, or a value that one command captures and a later one prints. It is a net for accidents, not a sandbox. Add [deny rules](https://code.claude.com/docs/en/permissions) for files that nobody in the project should read; `settings/deny-rules.json` in this plugin is an example to copy into `.claude/settings.json`.

`mal-learn-check` and `mal-lessons-extract` also refuse text that looks like a token, so a secret does not reach the lessons file.
