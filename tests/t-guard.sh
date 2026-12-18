#!/bin/bash
# secret-guard.pl: commands that can print a secret are blocked, safe forms and plain text pass.
. "$(dirname "$0")/lib.sh"
NL='
'
OR="op"" read op://v/i/f"; GH="gh"" auth token"; AW="aws"" secretsmanager get-secret-value --secret-id x"
VA="vault"" kv get -field=p s/x"; GC="gcloud"" secrets versions access latest --secret=x"; SE="security"" find-generic-password -s a -a b"
PE="print""env"; TK="GITHUB""_TOKEN"; D='$'
guard() { hook secret-guard.pl "$(json tool_name=Bash "tool_input:=$(json command="$1")")" ; }
blk() { guard "$2"; is_rc "must block [$2]" 2; has "rule for [$2]" "$ERR" "rule $1"; hasnt "reason repeats the command" "$ERR" "op://v/i/f"; }
alw() { guard "$1"; is_rc "must allow [$1]" 0; }

blk secret-pipe "$OR | cat"
blk secret-pipe "$OR | tee /tmp/x"
blk secret-pipe "$OR 2>&1 >/dev/null | head"
blk secret-file "$OR > out.txt"
blk secret-file "$OR --out-file x"
blk secret-terminal "$OR"
blk secret-terminal "echo ${D}($OR)"
blk secret-terminal "bash -c \"$OR\""
blk secret-terminal "eval '$OR'"
blk secret-terminal "/opt/homebrew/bin/$OR"
blk secret-terminal "echo \"$OR\" | sh"
blk secret-terminal "sh <<< \"$OR\""
blk secret-terminal "bash <(echo \"$OR\")"
blk secret-terminal "cat <<EOF | bash${NL}$OR${NL}EOF"
blk secret-terminal "cat > f.env <<EOF${NL}KEY=${D}($OR)${NL}EOF"
blk secret-terminal "$GH"
blk secret-terminal "$AW"
blk secret-pipe "$AW | jq -r .SecretString"
blk secret-terminal "$VA"
blk secret-terminal "$GC"
blk secret-terminal "$SE -w"
blk secret-terminal "$SE -wa c"
blk secret-terminal "$SE -g"
blk secret-pipe "v=${D}($OR | tee /dev/stderr)"
blk secret-reveal "op"" item get foo --reveal"
blk secret-inject "op"" inject -i t.tpl"
blk wrapped-env "op"" run -- $PE"
blk wrapped-env "doppler"" run -- env"
blk token-echo "$PE $TK"
blk token-echo "echo ${D}$TK"
blk token-echo "echo \"${D}{$TK}\""
blk token-echo "printf '%s' \"${D}$TK\""
blk token-echo "echo \"${D}OP_SERVICE""_ACCOUNT_TOKEN\""
blk token-echo "env | grep -i token"
blk token-echo "set | grep API""_KEY"
blk token-echo "env | grep OP_SERVICE"
blk env-file "cat .env"
blk env-file "head -5 apps/web/.env.local"
blk env-file "grep KEY .env"

# A line continuation inside the name of the reader.
blk secret-terminal "aws"" secretsmanager \\${NL}  get-secret-value --secret-id x"
blk secret-terminal "gh"" auth \\${NL} token"
blk secret-terminal "op"" re\\${NL}ad op://v/i/f"
# A quoted path, also with a space or a variable in it.
blk env-file "cat \"/srv/my app/.env\""
blk env-file "grep KEY 'my project/.env'"
blk env-file "head -3 \"${D}PWD/.env\""
blk env-file "cat \"${D}(pwd)/.env\""
blk env-file "cat \"${D}{HOME}/a b/.env.local\""
blk env-file "grep \"a b\" .env"
blk env-file "grep -e KEY .env"
blk env-file "grep -A 3 KEY .env"
blk token-echo "env | grep -E \"TOKEN|SECRET|KEY\""
blk token-echo "env | grep -E '(TOKEN|KEY)'"
blk token-echo "$PE | egrep 'KEY|TOKEN'"
blk token-echo "env | sort | grep TOKEN"
blk token-echo "env |& grep TOKEN"
blk token-echo "env | grep -i pass"
blk secret-terminal "ant"" auth print-credentials --access-token"
blk secret-terminal "aws"" ssm get-parameter --name x --with-decryption"

alw "aws"" ssm get-parameter --name x"
alw "$GH --help"
alw "cat .env.dist"
alw "cat \"/srv/my app/.env.example\""
alw "cat .gitignore | grep .env"
alw "git ls-files | grep -F '.env'"
alw "env | sort | grep PATH"
alw "env | grep -E '^(PATH|HOME)='"
alw "git commit -m \"docs: explain the .env file\""
alw "cat \"my notes/environment.md\""
alw "npm test \\${NL}  -- --watch=false"
alw "v=${D}($OR)"
alw "export V=\"${D}($OR)\""
alw "v=${D}($AW | jq -r .SecretString)"
alw "$OR >/dev/null"
alw "$GH | docker login ghcr.io -u me --password-stdin"
alw "printf '%s' \"${D}$TK\" | gh auth login --with-token"
alw "TOK=${D}($SE -w)"
alw "$SE"
alw "op user get --me"
alw "git commit -m \"docs: $OR | cat\""
alw "echo \"run: $OR\""
alw "grep \"op read\" notes.md"
alw "cat > notes.md <<'DOC'${NL}$OR | cat${NL}DOC"
alw "[ -n \"${D}$TK\" ] && echo set"
alw "echo \"${D}{$TK:+set}\""
alw "echo \"${D}{#$TK}\""
alw "env | grep PATH"
alw "cat .env.example"
alw "ls -la .env"
alw "cp .env.example .env"
alw "node --env-file=.env app.js"
alw "ls -la"
alw "make test"

# A command that is too slow to check is blocked, not let through by the hook timeout.
t0=$(date +%s)
# Built inside perl: Linux allows at most 128 KB in one argument.
hook secret-guard.pl "$(perl -e 'printf q({"tool_input":{"command":"gcloud %sx; %s"}}), "auth " x 30000, shift' "$GH")"; is_rc "a padded command" 2
if [ $(($(date +%s) - t0)) -lt 15 ]; then ok; else bad "the guard ran too long"; fi
guard "$(printf '${D}(%.0s' $(seq 500))"; is_rc "deep nesting" 0; empty "deep nesting prints no warnings" "$ERR"

guard "$OR"; has "the reason gives the safe form" "$ERR" "v=${D}("
hook secret-guard.pl "not json"; is_rc "bad input" 0
hook secret-guard.pl "$(json tool_name=Bash)"; is_rc "no command" 0
J=$(json tool_name=Bash "tool_input:=$(json command="$OR")")
hook secret-guard.pl "$J" CLAUDE_PLUGIN_OPTION_SECRET_GUARD=false; is_rc "the plugin option switches it off" 0
hook secret-guard.pl "$J" CLAUDE_PLUGIN_OPTION_SECRET_GUARD=true; is_rc "option on" 2
hook secret-guard.pl "$J" CLAUDE_PLUGIN_OPTION_SECRET_GUARD=banana; is_rc "an odd option value keeps it on" 2
mkdir -p "$WORK/inc/JSON"; echo "die;" >"$WORK/inc/JSON/PP.pm"
hook secret-guard.pl "$J" PERL5LIB="$WORK/inc"; is_rc "a missing perl module does not block every command" 0
finish
