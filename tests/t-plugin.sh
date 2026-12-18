#!/bin/bash
# Static checks: manifests, frontmatter, links, names used in the docs, syntax, private data.
. "$(dirname "$0")/lib.sh"
cd "$REPO" || exit 2
python3 - >"$WORK/static.out" 2>&1 <<'PY'
import json, re, subprocess, sys
from pathlib import Path
repo = Path.cwd(); plugin = repo / "plugins/multi-agent-loop"
bad, checked = [], 0
def check(ok, text):
    global checked
    checked += 1
    if not ok: bad.append(text)
manifest = json.loads((plugin / ".claude-plugin/plugin.json").read_text())
market = json.loads((repo / ".claude-plugin/marketplace.json").read_text())
hooks = json.loads((plugin / "hooks/hooks.json").read_text())
codex = json.loads((plugin / ".codex-plugin/plugin.json").read_text())
codex_market = json.loads((repo / ".agents/plugins/marketplace.json").read_text())
for key in ("name", "version", "description", "author", "homepage", "repository", "license", "keywords"):
    check(codex[key] == manifest[key], f"the Codex and Claude Code manifests differ in {key}")
check(not (plugin / "plugin.json").exists(), "Codex 0.164.0 drops the hooks of a plugin with a root plugin.json")
for key in ("hooks", "onboardingSkill"):
    check((plugin / codex[key]).is_file(), f"Codex manifest: no file for {key}")
check(codex_market["name"] == market["name"], "the two marketplaces have different names")
check((repo / codex_market["plugins"][0]["source"]["path"]).samefile(plugin), "Codex marketplace source is wrong")
check(market["plugins"][0]["name"] == manifest["name"], "marketplace and plugin names differ")
check((repo / market["plugins"][0]["source"]).samefile(plugin), "marketplace source is wrong")
check(f"## {manifest['version']} " in (repo / "CHANGELOG.md").read_text(), "CHANGELOG has no entry for this version")
check(not any("options" in o for o in manifest["userConfig"].values()), "userConfig options stop older versions from loading the plugin")
for event in hooks["hooks"].values():
    for group in event:
        for hook in group["hooks"]:
            name = re.search(r"CLAUDE_PLUGIN_ROOT}/([^\"]+)", hook["command"])[1]
            check((plugin / name).is_file(), f"hook script is missing: {name}")
for name in ("LICENSE", "NOTICE"):
    check((repo / name).read_bytes() == (plugin / name).read_bytes(), f"the plugin copy of {name} differs")
def front(path):
    text = path.read_text(); m = re.match(r"---\n(.*?)\n---\n", text, re.S)
    check(m, f"no frontmatter: {path}")
    return dict(re.findall(r"^(\w[\w-]*):[ ]*(.*)$", m[1], re.M)) if m else {}
skills = {p.parent.name for p in plugin.glob("skills/*/SKILL.md")}
agents = {p.stem for p in plugin.glob("agents/*.md")}
tools = {p.name for p in plugin.glob("bin/*")}
flows = {p.stem for p in plugin.glob("workflows/*.js")}
check(len(skills) == 11 and len(agents) == 5 and len(tools) == 11, f"unexpected parts: {len(skills)} {len(agents)} {len(tools)}")
for p in plugin.glob("skills/*/SKILL.md"):
    f = front(p)
    check(f.get("name") == p.parent.name, f"name differs from the folder: {p}")
    check(0 < len(f.get("description", "")) <= 1024, f"description length: {p}")
    check(len(p.read_text().splitlines()) < 200, f"200 lines or more: {p}")
roles = dict(re.findall(r'^    \[(\w+)\s*=> "(\w+)",', (plugin / "bin/mal-roles").read_text(), re.M))
for p in plugin.glob("agents/*.md"):
    f = front(p)
    check(f.get("name") == p.stem, f"name differs from the file: {p}")
    check(f.get("model") == roles.get(p.stem), f"mal-roles and {p.name} name different models")
docs = [p for p in repo.rglob("*.md") if ".git" not in p.parts and "results" not in p.parts]
for p in docs:
    text = p.read_text(); rel = p.relative_to(repo)
    for link in re.findall(r"\]\((?!https?:|#|mailto:)([^)#]+)", text):
        check((p.parent / link).exists(), f"{rel}: dead link {link}")
    for name in re.findall(r"multi-agent-loop:([a-z][a-z-]+)", text):
        check(name in skills | agents | flows, f"{rel}: unknown name multi-agent-loop:{name}")
    if p.name != "CHANGELOG.md":
        for name in re.findall(r"\bmal-[a-z]+(?:-[a-z]+)*\b", text):
            check(name in tools, f"{rel}: unknown tool {name}")
prices = (plugin / "skills/multi-agent-loop/references/models.md").read_text()
for model, a, b in re.findall(r'"(claude-[\w-]+)": \(([\d.]+), ([\d.]+)\),\n', (plugin / "scripts/mal_batch.py").read_text()):
    row = next((l for l in prices.splitlines() if model in l), "")
    cell = [float(x) for x in re.findall(r"[\d.]+", row.split("|")[-2])] if row else []
    check(cell == [float(a), float(b)], f"batch price of {model} differs from models.md")
# Private data. The patterns are general on purpose, so this file names nobody.
files = [p for p in repo.rglob("*") if p.is_file() and not {".git", "results", "__pycache__", ".ruff_cache"} & set(p.parts)]
images = {"assets/readme-hero.webp", "assets/how-a-run-works.webp", "assets/let-a-run-work-alone.webp", "docs/social-preview.jpg"}
for p in files:
    text = p.read_bytes().decode("utf-8", "replace"); rel = p.relative_to(repo)
    if rel.as_posix() in images:  # Pixel data can look like text, so check these for metadata only.
        check(not re.search(rb"EXIF|Exif\0|XMP |ns\.adobe\.com", p.read_bytes()), f"{rel}: image has metadata")
        continue
    check("\ufffd" not in text, f"{rel}: not a text file")
    for mail in re.findall(r"[\w.+-]+@(?!v\d)[\w-]+\.[\w.]+", text):
        check(mail.endswith(("example.com", "noreply.github.com")), f"{rel}: e-mail address")
    check(not re.search(r"/(?:Users|home)/[a-z]", text), f"{rel}: home folder path")
    check(not re.search(r"\b\d{1,2}/\d{1,2}/20\d\d\b", text) or rel.name == "t-lessons.sh", f"{rel}: date that is not ISO")
    check(not re.search(r"op:/{2}(?!v/)", text), f"{rel}: secret manager path")
print(f"checked={checked}")
print("\n".join(bad))
sys.exit(bool(bad) or checked < 100)
PY
if [ $? -eq 0 ]; then ok; else bad "static checks" "$(cat "$WORK/static.out")"; fi

for f in plugins/multi-agent-loop/bin/mal-* plugins/multi-agent-loop/scripts/*.sh tests/*.sh; do
  head -n 1 "$f" | grep -q 'bash\|^#' || bad "no header: $f"
  bash -n "$f" 2>"$WORK/.syn" && ok || bad "syntax: $f" "$(cat "$WORK/.syn")"
done
for f in plugins/multi-agent-loop/bin/*; do if [ -x "$f" ]; then ok; else bad "not executable: $f"; fi; done

# Every mal- command in the skills runs in a folder with a space, with real values put in.
run /bin/bash "$PLUGIN/bin/mal-run" start "$STORE" "$SID"
run /bin/bash -c 'cp "$1/seed/LEARNINGS.md" "$2/"' _ "$PLUGIN" "$STORE"
echo note >"$WORK/note.md"
count=0
while IFS= read -r line; do
  line=${line//'${CLAUDE_PLUGIN_DATA}'/$STORE}
  line=${line//'${CLAUDE_SESSION_ID}'/$SID}
  [ "$(wc -w <<<"$line")" -gt 2 ] || continue # a mention, not a command
  line=${line//'<store>'/\"$STORE\"}
  line=${line//'<session>'/\"$SID\"}
  line=${line//'<tag>,<tag>'/testing,hooks}
  line=${line//'<subject>'/a task}
  line=${line//'<note-file>'/note.md}
  line=${line//'<name>'/demo}
  line=${line//'<n>'/0}
  line=${line//'<check>'/true}
  line=${line//'bash verify-demo.sh'/true}
  case "$line" in *'<'* | *'mal-batch'*) continue ;; esac
  count=$((count + 1))
  run env PATH="$PLUGIN/bin:$PATH" bash -c "cd \"$WORK\" && $line"
  if [ "$RC" -ne 64 ] && [ "$RC" -ne 127 ]; then ok; else bad "documented command fails: $line" "$ERR"; fi
done < <(grep -hoE '`mal-[a-z-]+ [^`]+`' "$PLUGIN"/skills/*/SKILL.md | tr -d '`')
exists "the documented setup writes the agents in the test folder" "$CODEX_HOME/agents/multi-agent-loop-builder.toml"
if [ "$count" -ge 15 ]; then ok; else bad "only $count documented commands were found"; fi
finish
