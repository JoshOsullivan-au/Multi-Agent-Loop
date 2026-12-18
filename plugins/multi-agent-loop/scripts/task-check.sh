#!/bin/bash
# TaskCompleted hook. When the open run has a check recorded for this task
# (mal-run set-check --task <id or exact subject>), the task closes only when that check exits 0.
# A task with no check of its own is left alone: the check of the whole run belongs to the Stop
# gate, because it cannot pass while other tasks are still open.
# At most 3 blocks for each task, then the task closes with a warning.
. "$(dirname "$0")/lib.sh" || exit 0
mal_hook_input || exit 0
[ -f "$STATE/run-marker" ] && [ -s "$STATE/task-checks" ] || exit 0

cmd=$(TASK_ID=$(mal_field task_id) SUBJECT=$(mal_field task_subject) perl -ne '
  chomp;
  my ($task, $cmd) = split /\t/, $_, 2;
  if ($task eq $ENV{TASK_ID} || $task eq $ENV{SUBJECT}) { print $cmd; exit }
' "$STATE/task-checks")
[ -n "$cmd" ] || exit 0
mal_check "$cmd" && exit 0
key=$(printf '%s' "$cmd" | cksum | awk '{print $1}')
mal_block "task check" "$STATE/task-blocks-$key" 3 "the task is not complete: $WHY"
