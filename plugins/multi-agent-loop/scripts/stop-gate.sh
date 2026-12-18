#!/bin/bash
# Stop hook. Acts only in a session with an open run (state/<session>/run-marker).
#
# The stop goes through at once when the run is paused, or when the session is only waiting:
# a subagent, workflow, teammate or cloud session is in flight, or a one-shot wakeup is set.
# Otherwise it needs two things, and exits 2 with the reason when one is missing:
#   1. a recorded done check that exits 0 inside the time limit;
#   2. a lesson recorded in this run, or a reason why there is none.
# At most 2 blocks for each run, then the stop goes through with a warning.
. "$(dirname "$0")/lib.sh" || exit 0
mal_hook_input || exit 0
[ -f "$STATE/run-marker" ] || exit 0
[ ! -f "$STATE/paused" ] || exit 0

waiting=$(printf '%s' "$HOOK_JSON" | perl -MJSON::PP -e '
  local $/;
  my $d = JSON::PP->new->utf8->decode(scalar <STDIN>);
  my @t = ref $d->{background_tasks} eq "ARRAY" ? @{ $d->{background_tasks} } : ();
  my @c = ref $d->{session_crons} eq "ARRAY" ? @{ $d->{session_crons} } : ();
  for (@t) {
    next unless ref $_ eq "HASH";
    next unless ($_->{type} // "") =~ /^(?:subagent|workflow|teammate|cloud session)$/;
    next if ($_->{status} // "") =~ /^(?:completed|failed|killed|stopped|cancell?ed)$/;
    print 1; exit;
  }
  for (@c) { if (ref $_ eq "HASH" && exists $_->{recurring} && !$_->{recurring}) { print 1; exit } }
' 2>/dev/null)
[ -z "$waiting" ] || exit 0

block() { mal_block "stop gate" "$STATE/stop-blocks" 2 "$1"; }

cmd=$(sed -n 1p "$STATE/done-check" 2>/dev/null)
[ -n "$cmd" ] || block "this run has no done check, so nothing shows that the work is done.
Record one with mal-run set-check \"$STORE\" $SID -- <cmd>. If the run must wait for the human, use mal-run pause."
mal_check "$cmd" || block "$WHY
Fix the cause and run the check again. If the run must wait for the human, use mal-run pause."
[ ! -s "$STATE/no-lessons" ] || exit 0
mal_lesson_recorded "$STATE/run-marker" || block "the done check passes, but $WHY.
Add the lesson of this run to LEARNINGS.md, or close the run with
mal-run end \"$STORE\" $SID --no-lessons \"<reason>\""
exit 0
