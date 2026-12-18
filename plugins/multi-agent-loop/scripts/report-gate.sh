#!/bin/bash
# SubagentStop hook for the builder and reviewer agents of this plugin, in a session with an
# open run. Their report must hold one line of its own with the result of the done check:
#   exit=<n>              the real exit code of the last run
#   blocked: <reason>     the check could not be run
# The report is the last message, or the message input of the SubagentHandback tool when the
# agent delivered it that way. At most 2 blocks for each agent.
. "$(dirname "$0")/lib.sh" || exit 0
mal_hook_input || exit 0
[ -f "$STATE/run-marker" ] || exit 0
case "$(mal_field agent_type)" in multi-agent-loop:builder | multi-agent-loop:reviewer) ;; *) exit 0 ;; esac

found=$(printf '%s' "$HOOK_JSON" | perl -MJSON::PP -e '
  my $line = qr/^(?:exit=\d+|blocked:[ \t]*\S.*)[ \t\r]*$/m;
  my $js = JSON::PP->new->utf8;
  my $d = do { local $/; $js->decode(scalar <STDIN>) };
  my $m = $d->{last_assistant_message};
  if (defined $m && !ref $m && $m =~ $line) { print 1; exit }
  my $path = $d->{agent_transcript_path};
  exit unless defined $path && !ref $path && open my $fh, "<", $path;
  my $report = "";
  while (<$fh>) {
    next unless /SubagentHandback/;
    my $e = eval { $js->decode($_) } or next;
    my $c = ref $e->{message} eq "HASH" ? $e->{message}{content} : undef;
    for (ref $c eq "ARRAY" ? @$c : ()) {
      next unless ref $_ eq "HASH" && ($_->{name} // "") eq "SubagentHandback" && ref $_->{input} eq "HASH";
      $report = $_->{input}{message} // "";
    }
  }
  print 1 if $report =~ $line;
' 2>/dev/null)
[ -z "$found" ] || exit 0

id=$(mal_field agent_id)
mal_session_ok "$id" || id=$(printf '%s' "$id" | cksum | awk '{print $1}')
mal_block "report gate" "$STATE/report-blocks-$id" 2 "the report has no result line.
Run the done check, then end the report with its real result on a line of its own: exit=<n>
If the check cannot run, write: blocked: <reason>"
