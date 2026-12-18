# shellcheck shell=bash disable=SC2034
# Shared shell functions for the hooks and the bin/ tools. Source this file.
# Works with bash 3.2 (stock macOS) and core perl. Nothing here writes outside the store.
#
# The store is the folder that holds LEARNINGS.md, roles.conf and state/<session>/.
# Order: MAL_HOME, then CLAUDE_PLUGIN_DATA (set for hooks), then the caller's argument.

NOT_WRITABLE='state folder not writable: run this command outside the sandbox'
MAL_LOCK=
MAL_TMP=

mal_cleanup() {
  [ -z "$MAL_LOCK" ] || rmdir "$MAL_LOCK" 2>/dev/null
  [ -z "$MAL_TMP" ] || rm -f "$MAL_TMP"
}
trap mal_cleanup EXIT

# mal_store [ARG]: sets STORE, or returns 1 when no path is known. Codex leaves the plugin's
# variables in a skill as they are, so a name with ${ in it is not a path.
mal_store() {
  STORE=${MAL_HOME:-${CLAUDE_PLUGIN_DATA:-${1:-}}}
  STORE=${STORE%/}
  case "$STORE" in
    '' | *'${'*)
      [ -z "${CODEX_THREAD_ID:-}" ] ||
        echo "Use the store from the 'multi-agent-loop values' lines at the start of the session." >&2
      return 1
      ;;
  esac
}

# mal_session_ok ID: true for an id that is safe as one folder name.
mal_session_ok() {
  case "$1" in '' | [!A-Za-z0-9]* | *[!A-Za-z0-9._-]*) return 1 ;; esac
}

# mal_lock PATH: mkdir lock. Waits at most 5 s and removes a lock older than 10 s.
# Returns 1 when the folder is not writable, 3 when the lock stays busy.
mal_lock() {
  local tries=0 dir
  dir=$(dirname "$1")
  while ! mkdir "$1" 2>/dev/null; do
    [ -d "$dir" ] && [ -w "$dir" ] || return 1
    if perl -e 'my @s = stat shift; exit(@s && time - $s[9] > 10 ? 0 : 1)' "$1"; then
      rmdir "$1" 2>/dev/null
    fi
    tries=$((tries + 1))
    [ "$tries" -lt 50 ] || return 3
    sleep 0.1
  done
  MAL_LOCK=$1
}

mal_unlock() {
  [ -z "$MAL_LOCK" ] || rmdir "$MAL_LOCK" 2>/dev/null
  MAL_LOCK=
}

# mal_write PATH TEXT: atomic write, mode 600.
mal_write() {
  local tmp="$1.tmp.$$"
  if (umask 077 && printf '%s\n' "$2" >"$tmp") 2>/dev/null && mv -f "$tmp" "$1" 2>/dev/null; then
    return 0
  fi
  rm -f "$tmp" 2>/dev/null
  return 1
}

# mal_bump FILE: adds 1 to the counter in FILE under a lock and sets COUNT.
mal_bump() {
  mal_lock "$1.lock" || return $?
  COUNT=$(cat "$1" 2>/dev/null)
  case "$COUNT" in '' | *[!0-9]*) COUNT=0 ;; esac
  COUNT=$((COUNT + 1))
  mal_write "$1" "$COUNT"
  local rc=$?
  mal_unlock
  return "$rc"
}

# mal_block GATE COUNTER MAX REASON: exits 2 with the reason. After MAX blocks, or when the
# counter cannot be kept, it exits 0 with a warning, so a gate never traps a session.
mal_block() {
  if ! mal_bump "$2"; then
    printf 'multi-agent-loop %s: warning: cannot count blocks in %s; not blocking.\n%s\n' "$1" "$2" "$4" >&2
    exit 0
  fi
  if [ "$COUNT" -gt "$3" ]; then
    printf 'multi-agent-loop %s: blocked %s times already, so this goes through. The problem is still open: escalate to the human.\n%s\n' "$1" "$3" "$4" >&2
    exit 0
  fi
  printf 'multi-agent-loop %s: %s\n(block %s of %s)\n' "$1" "$4" "$COUNT" "$3" >&2
  exit 2
}

# mal_limit: prints the done-check limit in seconds (1 to 570, default 90).
mal_limit() {
  local n=${MAL_CHECK_LIMIT:-${CLAUDE_PLUGIN_OPTION_CHECK_LIMIT_SECONDS:-90}}
  case "$n" in '' | *[!0-9]* | 0*) n=90 ;; esac
  [ "${#n}" -le 3 ] && [ "$n" -le 570 ] || n=570
  printf '%s' "$n"
}

# mal_check CMD: runs CMD with bash in its own process group, stdin from /dev/null. The whole
# group is killed at the limit and when CMD ends. Returns 0 on exit 0, else sets WHY and returns 1.
mal_check() {
  local limit res
  limit=$(mal_limit)
  MAL_TMP=$(mktemp "${TMPDIR:-/tmp}/mal-check.XXXXXX" 2>/dev/null) || {
    WHY="the done check did not run: no temp file under \$TMPDIR"
    return 1
  }
  res=$(perl -e '
    my ($limit, $out, $cmd) = @ARGV;
    my $pid = fork;
    if (!defined $pid) { print "exit=125"; exit 0 }
    if ($pid == 0) {
      setpgrp(0, 0);
      open STDIN, "<", "/dev/null";
      open STDOUT, ">", $out or exit 125;
      open STDERR, ">&", \*STDOUT;
      exec("bash", "-c", $cmd) or exit 127;
    }
    setpgrp($pid, $pid);
    my $hit = 0;
    $SIG{ALRM} = sub { $hit = 1; kill "KILL", -$pid };
    alarm $limit;
    my $st = 0;
    while (1) {
      my $r = waitpid($pid, 0);
      if ($r == $pid) { $st = $?; last }
      last if $r == -1 && !$!{EINTR};
    }
    alarm 0;
    kill "KILL", -$pid;
    if ($hit) { print "limit" }
    elsif ($st & 127) { printf "exit=%d", 128 + ($st & 127) }
    else { printf "exit=%d", $st >> 8 }
  ' "$limit" "$MAL_TMP" "$1" 2>/dev/null)
  case "$res" in
    exit=0) WHY= ;;
    limit) WHY="the done check ran over $limit s and was killed with its children" ;;
    exit=126 | exit=127) WHY="the done check did not run ($res)" ;;
    exit=*) WHY="the done check failed with $res" ;;
    *) WHY="the done check could not be started" ;;
  esac
  [ -z "$WHY" ] || WHY="$WHY.
Done check: $1
Last 20 lines of its output:
$(tail -n 20 "$MAL_TMP" 2>/dev/null)"
  rm -f "$MAL_TMP"
  MAL_TMP=
  [ -z "$WHY" ]
}

# mal_cksum FILE: first field of cksum, or "none".
mal_cksum() {
  if [ -f "$1" ]; then cksum <"$1" | awk '{print $1}'; else printf 'none\n'; fi
}

# mal_lesson_recorded: true when LEARNINGS.md changed since the run started and holds an entry
# dated on or after the start day. Else sets WHY. Needs STORE and the marker path.
mal_lesson_recorded() {
  local lessons="$STORE/LEARNINGS.md" start sum
  start=$(sed -n 1p "$1" 2>/dev/null)
  sum=$(sed -n 2p "$1" 2>/dev/null)
  case "$start" in '' | *[!0-9]*) start= ;; esac
  if [ -z "$start" ] || [ -z "$sum" ]; then
    WHY="the run marker is damaged, so no change can be shown"
    return 1
  fi
  if [ "$(mal_cksum "$lessons")" = "$sum" ]; then
    WHY="$lessons has not changed since the run started"
    return 1
  fi
  perl -e '
    my ($path, $start) = @ARGV;
    my @t = localtime $start;
    my $day = sprintf "%04d-%02d-%02d", $t[5] + 1900, $t[4] + 1, $t[3];
    open my $fh, "<", $path or exit 1;
    my ($fence, $entry) = (0, 0);
    while (<$fh>) {
      if (/^\s*```/) { $fence = !$fence; next }
      next if $fence;
      if (/^#/) { $entry = /^### L-\d+/; next }
      next unless $entry && /^- Seen:/;
      while (/(?<!\d)(\d{4}-\d\d-\d\d)(?!\d)/g) { exit 0 if $1 ge $day }
    }
    exit 1;
  ' "$lessons" "$start" 2>/dev/null && return 0
  WHY="$lessons has no entry whose Seen line holds a date (YYYY-MM-DD) from this run"
  return 1
}

# mal_hook_input: reads the hook JSON from stdin into HOOK_JSON and sets SID and STATE.
# Returns 1 unless the store is known, the JSON is an object and the session id is safe.
mal_hook_input() {
  HOOK_JSON=$(cat 2>/dev/null)
  mal_store || return 1
  [ -n "$HOOK_JSON" ] || return 1
  SID=$(mal_field session_id)
  mal_session_ok "$SID" || return 1
  STATE="$STORE/state/$SID"
}

# mal_field KEY: prints one string field of the hook JSON on one line.
mal_field() {
  printf '%s' "$HOOK_JSON" | perl -MJSON::PP -e '
    local $/;
    my $d = eval { JSON::PP->new->utf8->decode(scalar <STDIN>) };
    exit 1 unless ref $d eq "HASH";
    my $v = $d->{ $ARGV[0] };
    exit 0 if !defined $v || ref $v;
    $v =~ s/[\r\n\t]+/ /g;
    binmode STDOUT, ":utf8";
    print $v;
  ' "$1" 2>/dev/null
}
