#!/usr/bin/perl
# secret-guard.pl: PreToolUse hook for Bash. Blocks (exit 2) a command that can print a secret
# into the transcript. A printed secret cannot be taken back, so this hook acts in every
# session, not only in a run. The plugin option secret_guard set to false switches it off.
#
# Rules:
#   secret-terminal  a secret reader whose output is not captured
#   secret-pipe      its output goes into a pipe
#   secret-file      its output goes to a file
#   secret-reveal    op item get --reveal
#   secret-inject    op inject
#   wrapped-env      op run, doppler run and similar tools around env or printenv
#   token-echo       echo, printf or printenv of a variable named like a secret, or env | grep for one
#   env-file         cat, head, grep and similar tools on a .env file
# Readers: op, gh, aws, gcloud, az, vault, doppler, pass, bw, security, ant (see @READERS).
#
# Safe forms: v=$(reader ...), also with a filter in the capture; reader >/dev/null;
# reader | tool --password-stdin (or --with-token).
#
# Quoted strings, comments and quoted heredocs are removed before the match, so text that only
# mentions a reader passes. Text that a shell will run is matched: bash -c, eval, a pipe into
# sh, <(...), and $(...) inside double quotes or an unquoted heredoc.
# Known limits: other interpreters (python -c, node -e), remote shells (ssh host "..."), and a
# value captured in one command and printed by a later one. This is a text heuristic, not a
# sandbox. A command that takes over 5 seconds to check is blocked. The reason names the rule and
# never repeats the command. Bad input exits 0.
use strict;
use warnings;
no warnings 'recursion';
use POSIX ();

# A missing module would end perl with exit code 2, which blocks every Bash command.
BEGIN { eval { require JSON::PP; 1 } or exit 0 }

# ---- strip text that the shell does not run --------------------------

# 1 while the command feeds text to a shell: every quoted string and
# heredoc body is then matched as a command.
our $FEED = 0;

# A quoted regular expression in one word. It is kept with its operators turned into dots.
my $PATTERN = qr{^[\w./^\$|()*+?\\-]+$};

# Index just past the closing ) of a $( that opened before $i.
sub paren_end {
    my ($s, $i) = @_;
    my $n = length $s;
    my $d = 1;
    while ($i < $n) {
        my $c = substr($s, $i, 1);
        if ($c eq "\\") { $i += 2; next }
        if ($c eq "'") { my $e = index($s, "'", $i + 1); return $n if $e < 0; $i = $e + 1; next }
        if ($c eq '"') { $i = dq_end($s, $i + 1); next }
        if ($c eq '`') { my $e = index($s, '`', $i + 1); return $n if $e < 0; $i = $e + 1; next }
        if ($c eq '(') { $d++; $i++; next }
        if ($c eq ')') { $d--; $i++; return $i if $d == 0; next }
        $i++;
    }
    return $n;
}

# Index just past the closing " of a double-quoted string that opened before $i.
sub dq_end {
    my ($s, $i) = @_;
    my $n = length $s;
    while ($i < $n) {
        my $c = substr($s, $i, 1);
        if ($c eq "\\") { $i += 2; next }
        if ($c eq '"') { return $i + 1 }
        if (substr($s, $i, 2) eq '$(') { $i = paren_end($s, $i + 2); next }
        if ($c eq '`') { my $e = index($s, '`', $i + 1); return $n if $e < 0; $i = $e + 1; next }
        $i++;
    }
    return $n;
}

# The kept part of a double-quoted body: expansions only, literal text dropped.
sub dq_keep {
    my ($b) = @_;
    my $o = '';
    my $n = length $b;
    my $i = 0;
    while ($i < $n) {
        my $c = substr($b, $i, 1);
        if ($c eq "\\") { $i += 2; next }
        if (substr($b, $i, 2) eq '$(') {
            my $e = paren_end($b, $i + 2);
            $o .= '$(' . strip(substr($b, $i + 2, $e - $i - 3)) . ')';
            $i = $e;
            next;
        }
        if ($c eq '`') {
            my $e = index($b, '`', $i + 1);
            $e = $n if $e < 0;
            $o .= '`' . strip(substr($b, $i + 1, $e - $i - 1)) . '`';
            $i = $e + 1;
            next;
        }
        if ($c eq '$' && substr($b, $i + 1) =~ /^(\{[^}]*\}|[A-Za-z_][A-Za-z0-9_]*)/) {
            $o .= ' $' . $1 . ' ';
            $i += 1 + length $1;
            next;
        }
        $i++;
    }
    return $o;
}

# True when the stripped text so far ends with bash -c, sh -c, zsh -c or eval.
sub runs_string {
    my ($o) = @_;
    return $o =~ /(?:^|[\s;&|(`])(?:\S*\/)?(?:(?:ba|z)?sh(?:\s+-[A-Za-z]+)*\s+-[A-Za-z]*c[A-Za-z]*|eval)\s+$/;
}

# What stays of a quoted string after its text is dropped: a .env file name at the end of a path.
sub env_tail {
    my ($b) = @_;
    return $b =~ m{(/\.env(?:\.[\w-]+)*)$} ? $1 : '';
}

sub strip {
    my ($s) = @_;
    my $o = '';
    my $n = length $s;
    my $i = 0;
    my @here;
    while ($i < $n) {
        my $c = substr($s, $i, 1);
        if (substr($s, $i, 2) eq "\\\n") { $i += 2; next }    # a line continuation
        if ($c eq "\\") { $o .= substr($s, $i, 2); $i += 2; next }
        if ($c eq "\n") {
            $o .= "\n";
            $i++;
            while (@here) {    # the heredoc bodies that start on this line
                my ($delim, $tabs, $quoted) = @{ shift @here };
                my $body = '';
                while ($i < $n) {
                    my $e = index($s, "\n", $i);
                    my $line = $e < 0 ? substr($s, $i) : substr($s, $i, $e - $i);
                    $i = $e < 0 ? $n : $e + 1;
                    $line =~ s/^\t+// if $tabs;
                    last if $line eq $delim;
                    $body .= "$line\n";
                }
                # A body fed to a shell is a script. With an unquoted
                # delimiter, $(...) and backticks run. A quoted one is plain text.
                if ($FEED) { $o .= ' ( ' . strip($body) . " )\n" }
                elsif (!$quoted) { $o .= dq_keep($body) . "\n" }
            }
            next;
        }
        if ($c eq '#' && ($i == 0 || substr($s, $i - 1, 1) =~ /[\s;&|(]/)) {
            my $e = index($s, "\n", $i);
            $i = $e < 0 ? $n : $e;
            next;
        }
        if (substr($s, $i, 3) eq '<<<') {    # here-string: its word is read as below
            $o .= '<<< ';
            $i += 3;
            next;
        }
        if (substr($s, $i, 2) eq '<<'
            && substr($s, $i) =~ /^<<(-?)[ \t]*(?:'([^'\n]*)'|"([^"\n]*)"|(\\?)([A-Za-z0-9_.-]+))/) {
            my $delim = defined $2 ? $2 : defined $3 ? $3 : $5;
            my $quoted = (defined $2 || defined $3 || (defined $4 && $4 eq "\\")) ? 1 : 0;
            push @here, [$delim, $1 eq '-', $quoted];
            $o .= '<<H ';
            $i += length $&;
            next;
        }
        if ($c eq "'" || ($c eq '$' && substr($s, $i + 1, 1) eq "'")) {
            my $st = $c eq '$' ? $i + 2 : $i + 1;
            my $e = index($s, "'", $st);
            $e = $n if $e < 0;
            my $body = substr($s, $st, $e - $st);
            $i = $e + 1;
            if ($FEED || runs_string($o)) { $o .= ' ( ' . strip($body) . ' ) ' }
            elsif ($body =~ m{^[\w./-]+$}) { $o .= $body }    # one word, as a grep pattern
            elsif ($body =~ $PATTERN) { (my $p = $body) =~ s/[^\w.\/-]/./g; $o .= $p }
            else { $o .= "''" . env_tail($body) }
            next;
        }
        if ($c eq '"') {
            my $e = dq_end($s, $i + 1);
            my $body = substr($s, $i + 1, $e - $i - 2);
            $i = $e;
            if ($FEED || runs_string($o)) {
                (my $r = $body) =~ s/\\(["\\\$`])/$1/g;
                $o .= ' ( ' . strip($r) . ' ) ';
            } elsif ($body =~ m{^[\w./-]+$}) {
                $o .= $body;    # one word, as a grep pattern
            } elsif ($body =~ $PATTERN && $body !~ /\$\w/) {
                (my $p = $body) =~ s/[^\w.\/-]/./g;
                $o .= $p;
            } else {
                $o .= '"' . dq_keep($body) . '"' . env_tail($body);
            }
            next;
        }
        $o .= $c;
        $i++;
    }
    return $o;
}

# ---- shell structure on the stripped text --------------------------------

# Stack of open substitutions and groups before $pos: [type, index], type C is
# $(, B is a backtick, P is a plain (.
sub stack_at {
    my ($s, $pos) = @_;
    my @st;
    my $i = 0;
    while ($i < $pos) {
        my $c = substr($s, $i, 1);
        if ($c eq "\\") { $i += 2; next }
        if ($c eq '$' && substr($s, $i + 1, 1) eq '(') { push @st, ['C', $i]; $i += 2; next }
        if ($c eq '(') { push @st, ['P', $i]; $i++; next }
        if ($c eq ')') { pop @st; $i++; next }
        if ($c eq '`') {
            if (@st && $st[-1][0] eq 'B') { pop @st } else { push @st, ['B', $i] }
            $i++;
            next;
        }
        $i++;
    }
    return @st;
}

# True when the innermost $( or backtick around $pos is the right-hand side of a
# variable assignment: v=$(...), export v="$(...)", local v=`...`.
sub captured {
    my ($s, $pos) = @_;
    my @st = stack_at($s, $pos);
    for (my $k = $#st; $k >= 0; $k--) {
        my ($t, $at) = @{ $st[$k] };
        next if $t eq 'P';
        my $before = substr($s, 0, $at);
        return ($before =~ /(?:^|[\s;&|(])[A-Za-z_][A-Za-z0-9_]*\+?="?$/) ? 1 : 0;
    }
    return 0;
}

# The simple command that starts at $pos: text up to the first pipe, list
# operator or closing bracket at the same depth. Returns (stage, piped), where
# piped is 1 when the stage output goes into a pipe.
sub stage_at {
    my ($s, $pos) = @_;
    my $n = length $s;
    my $d = 0;
    my $i = $pos;
    while ($i < $n) {
        my $c  = substr($s, $i, 1);
        my $c2 = substr($s, $i, 2);
        if ($c eq "\\") { $i += 2; next }
        if ($c2 eq '$(') { $d++; $i += 2; next }
        if ($c eq '(') { $d++; $i++; next }
        if ($c eq ')') { last if $d == 0; $d--; $i++; next }
        if ($d == 0) {
            last if $c eq '`' || $c eq ';' || $c eq "\n";
            last if $c2 eq '&&' || $c2 eq '||';
            return (substr($s, $pos, $i - $pos), 1) if $c eq '|';
            if ($c eq '&') {
                my $prev = $i > 0 ? substr($s, $i - 1, 1) : '';
                my $next = substr($s, $i + 1, 1);
                last unless $prev eq '>' || $next eq '>';
            }
        }
        $i++;
    }
    return (substr($s, $pos, $i - $pos), 0);
}

# Where descriptor $want (1 or 2) of a stage goes: 'file', 'null', 'fd' (another
# descriptor, which reaches the terminal) or '' (no redirect).
sub fd_target {
    my ($stage, $want) = @_;
    my $last = '';
    while ($stage =~ /(\d*)(&?)(>>?\|?)(&?)\s*([^\s;|&()<>]*)/g) {
        my ($fd, $amp1, $op, $amp2, $target) = ($1, $2, $3, $4, $5);
        my $mine = $amp1 eq '&' || ($want == 1 ? ($fd eq '' || $fd eq '1') : $fd eq '2');
        next unless $mine;
        $target =~ s/^["']+|["']+$//g;
        if ($amp2 eq '&') {
            next if $target eq $want;
            $last = ($target =~ /^\d+-?$|^-$/) ? 'fd' : 'file';
            next;
        }
        return 'file' unless $target eq '/dev/null';
        $last = 'null';
    }
    return $last;
}

my $B = qr/(?:^|[\s;|&(`])(?:\S*\/)?/;    # start of a command word

# Each reader prints a secret on stdout. The last part of a name may need a flag (see needs).
my $ARGS = qr/(?:[^;&|\n]*?\s)?/;
my @READERS = (
    qr/op\s+${ARGS}read/,
    qr/gh\s+auth\s+token/,
    qr/gh\s+auth\s+status(?=[^;&|\n]*\s(?:-t|--show-token))/,
    qr/aws\s+${ARGS}secretsmanager\s+get-secret-value/,
    qr/aws\s+${ARGS}ssm\s+get-parameters?(?:-by-path)?(?=[^;&|\n]*\s--with-decryption)/,
    qr/gcloud\s+${ARGS}secrets\s+versions\s+access/,
    qr/gcloud\s+${ARGS}auth\s+${ARGS}print-(?:access|identity)-token/,
    qr/az\s+keyvault\s+secret\s+show/,
    qr/vault\s+(?:kv\s+get|read)/,
    qr/doppler\s+secrets\s+(?:get|download)/,
    qr/pass\s+show/,
    qr/bw\s+get\s+(?:password|item|totp)/,
    qr/ant\s+auth\s+print-credentials/,
    qr/security\s+find-[\w-]*password(?=[^;&|\n]*\s-[A-Za-z]*[wg])/,
);
my $READER = do { my $all = join '|', @READERS; qr/$all/ };

# Tools that take a secret on stdin on purpose.
my $STDIN_OK = qr/\s--(?:password-stdin|with-token)(?=\s|$)/;
my $SECRET_VAR = qr/[A-Z0-9_]*(?:TOKEN|SECRET|PASSWORD|PASSWD|API_?KEY|SECRET_KEY|ACCESS_KEY|PRIVATE_KEY)/;

# The rest of the pipeline after the stage that starts at $pos.
sub after_pipe {
    my ($s, $pos) = @_;
    my $out = '';
    while (1) {
        my ($stage, $piped) = stage_at($s, $pos);
        return $out unless $piped;
        $pos += 1 + length $stage;
        $pos++ if substr($s, $pos, 1) eq '&';    # |&
        my ($next) = stage_at($s, $pos);
        $out .= " | $next";
    }
}

sub check {
    my ($raw) = @_;
    local $FEED = 0;
    my $cmd = strip($raw);

    # Text fed to a shell: strip again with every string and heredoc body read as a command.
    my $SH = qr/(?:^|[\s;&|(`])(?:\S*\/)?(?:ba|z)?sh(?=\s|$|[;&|)])/;
    if ($cmd =~ /\|&?\s*$SH/ || $cmd =~ /$SH(?:\s+-[A-Za-z]+)*\s*<(?:<|\()/) {
        $FEED = 1;
        $cmd = strip($raw);
    }

    while ($cmd =~ /${B}($READER)(?=\s|$|[)`"|;&>])/g) {
        my ($name, $start) = ($1, pos $cmd);
        my ($stage, $piped) = stage_at($cmd, $start);
        next if $stage =~ /(?:^|\s)--help(?:\s|$)/;
        my $captured = captured($cmd, $start);
        if ($name =~ /^security/ && $stage =~ /\s-[A-Za-z]*g/ && fd_target($stage, 2) ne 'null') {
            return 'secret-terminal';    # -g prints on stderr
        }
        if ($piped) {
            my $rest = after_pipe($cmd, $start);
            next if $rest =~ $STDIN_OK;
            next if $captured && $rest !~ /\|\s*(?:\S*\/)?tee\b|\/dev\/(?:stderr|tty)|>&2/;
            return 'secret-pipe';
        }
        return 'secret-file' if $stage =~ /(?:^|\s)--out-file(?:[=\s]|$)/;
        return 'secret-file' if $name =~ /^op/ && $stage =~ /(?:^|\s)-o(?:[=\s]|$)/;
        my $out = fd_target($stage, 1);
        next if $out eq 'null';
        return 'secret-file' if $out eq 'file';
        return 'secret-terminal' if $out eq 'fd' || !$captured;
    }

    while ($cmd =~ /${B}op\s+item\s+get(?=\s|$)/g) {
        my ($stage) = stage_at($cmd, pos $cmd);
        return 'secret-reveal' if $stage =~ /(?:^|\s)--reveal(?:[=\s]|$)/;
    }
    return 'secret-inject' if $cmd =~ /${B}op\s+inject(?=\s|$)/;
    while ($cmd =~ /${B}(?:op\s+run|doppler\s+run|infisical\s+run|aws-vault\s+exec)(?=\s|$)/g) {
        my ($stage) = stage_at($cmd, pos $cmd);
        return 'wrapped-env' if $stage =~ /(?:^|\s)--\s+(?:\S*\/)?(?:env\s*$|env\s*\d*>|printenv(?=\s|$))/;
    }

    return 'token-echo' if $cmd =~ /${B}printenv(?:\s+-\S+)*\s+$SECRET_VAR\b/;
    while ($cmd =~ /${B}(?:echo|printf)(?=\s)/g) {
        my $start = pos $cmd;
        my ($stage, $piped) = stage_at($cmd, $start);
        next unless $stage =~ /\$(?:$SECRET_VAR\b|\{$SECRET_VAR\b(?!:?\+))/;
        next if fd_target($stage, 1) =~ /^(?:file|null)$/ || captured($cmd, $start);
        next if $piped && after_pipe($cmd, $start) =~ $STDIN_OK;
        return 'token-echo';
    }
    while ($cmd =~ /${B}(?:env|set|printenv|export)(?:\s+-\S+)*\s*(?=\|)/g) {
        my $rest = after_pipe($cmd, pos $cmd);
        while ($rest =~ /\|\s*(?:\S*\/)?(?:[ef]?grep|rg)(?=\s)([^|]*)/g) {
            my $args = $1;
            next if $args =~ /\s-[A-Za-z]*[qc]/;
            return 'token-echo' if $args =~ /TOKEN|SECRET|PASS|KEY|CREDENTIAL|OP_SERVICE/i;
        }
    }

    while ($cmd =~ /${B}(cat|bat|less|more|head|tail|strings|xxd|od|[ef]?grep|rg|sed|awk)(?=\s)/g) {
        my ($tool, $start) = ($1, pos $cmd);
        my ($stage) = stage_at($cmd, $start);
        next if fd_target($stage, 1) eq 'null' || captured($cmd, $start);
        next if $tool =~ /grep|rg/ && $stage =~ /\s-[A-Za-z]*[qcl]/;
        next if $tool eq 'sed' && $stage =~ /\s-[A-Za-z]*i/;
        $stage =~ s/\d*>>?\|?\s*\S+//g;    # a file that is written, not read
        # The first word after the options of grep is the pattern, not a file.
        if ($tool =~ /grep|rg/ && $stage !~ /\s-(?:[A-Za-z]*[ef]|-regexp|-file)/) {
            $stage =~ s/^((?:\s+-\S+)*)\s+\S+/$1/;
        }
        return 'env-file' if $stage =~ /(?:^|[\s\/<])\.env(?!\.(?:example|sample|template|dist)\b)(?:\.[\w-]+)*(?=\s|$)/;
    }
    return '';
}

my %WHY = (
    'secret-terminal' => 'the output of a secret reader is not captured, so it reaches the transcript.',
    'secret-pipe'     => 'the output of a secret reader goes into a pipe, and the next program can print it.',
    'secret-file'     => 'the output of a secret reader goes to a file on disk.',
    'secret-reveal'   => 'op item get with --reveal prints the secret.',
    'secret-inject'   => 'op inject writes secrets into its output.',
    'wrapped-env'     => 'env or printenv prints every secret that the wrapper injects.',
    'token-echo'      => 'this prints a variable whose name says that it holds a secret.',
    'env-file'        => 'this prints a .env file, which usually holds secrets.',
);

exit 0 if lc($ENV{CLAUDE_PLUGIN_OPTION_SECRET_GUARD} // '') =~ /^(?:false|0|no|off)$/;

# The hook timeout would let a slow command through, so stop first and block. POSIX delivers the
# signal at once; a plain %SIG handler waits for a running match to end.
POSIX::sigaction(POSIX::SIGALRM(), POSIX::SigAction->new(sub {
    syswrite STDERR, "multi-agent-loop secret guard: blocked: the command is too long to check in time. Split it, or put it in a script file.\n";
    POSIX::_exit(2);
}));
alarm 5;

my $rc = 0;
eval {
    local $/;
    my $d = JSON::PP->new->utf8->decode(scalar(<STDIN>) // '');
    my $cmd = ref $d eq 'HASH' && ref $d->{tool_input} eq 'HASH' ? $d->{tool_input}{command} : undef;
    if (defined $cmd && !ref $cmd && (my $rule = check($cmd))) {
        print STDERR "multi-agent-loop secret guard: blocked by rule $rule: $WHY{$rule}\n",
            "Safe forms: v=\$(reader ...), reader >/dev/null, or reader | tool --password-stdin. ",
            "To test that a variable is set: [ -n \"\$NAME\" ] && echo set\n";
        $rc = 2;
    }
};
exit $rc;
