# Example: a launcher that hangs

This run is made up to show the steps. The store is `/data/mal` and the session is `s1`.

**Goal.** `bin/launch` starts a server with a token from a secret manager. Sometimes it never returns.

**Open the run and prove the check.**

```
mal-run start "/data/mal" "s1"
mal-verify-template launch > verify-launch.sh      # then fill in the checks
mal-rerun --red "/data/mal" "s1" -- bash verify-launch.sh
  FAIL 1 hang: still running after 10 s
  exit=1
  RED ok
mal-run set-check "/data/mal" "s1" -- bash verify-launch.sh
```

The check covers the reported hang, an empty token, a missing secret tool, a slow tool that does work, and processes left behind.

**Brief one builder.** It owns `bin/launch` only. It reports `exit=0`.

**Rerun the claim.**

```
mal-rerun --claim 0 -- bash verify-launch.sh
  FAIL 5 leftovers: 1 process still running
  exit=1
  MISMATCH claim=0 actual=1
```

The builder killed the launcher but not its children. The task goes back with this output. The second fix kills the process group, and the rerun prints `MATCH claim=0 actual=0`.

**Review.** A fresh reviewer finds that the fake secret tool in the test stops on SIGTERM and the real one ignores it. The orchestrator confirms that with the real tool, changes the fake, sees the check fail, and sends it back. The next rerun passes and the next review has no high finding.

**Close.** One lesson goes into `LEARNINGS.md`: "a timeout kills the process group, and the test forks a child that ignores SIGTERM". Then `mal-run end "/data/mal" "s1"`.
