#!/usr/bin/env bash
# kolkov-pack: push the changes made in a Prism instance to this repo.
# Prism runs it as the instance's post-exit command; it uses $INST_MC_DIR, which Prism sets.
# Manual run: INST_MC_DIR=/path/to/instance/minecraft prism-sync.sh
#
# Only real changes are pushed: the instance is compared with what packwiz-installer (the
# pre-launch command) last installed, recorded in packwiz.json. A mod the installer put there and
# that is now gone was removed by you; a jar the installer doesn't know was added by you; a config
# whose hash differs from the installed one was changed by you. Everything else in the repo is left
# alone, so a stale instance can't undo changes others pushed meanwhile.
set -uo pipefail

REPO="${KOLKOV_REPO:-$HOME/kolkov-pack}"
MC="${INST_MC_DIR:?run from Prism, or set INST_MC_DIR}"
LOG="$REPO/../kolkov-sync.log"
# Client-only mods: kept off the server. Same list the server uses.
CLIENT_ONLY='sodium-* iris-* Essential_* xaerominimap-* xaeroworldmap-* entityculling-* dynamic-fps-* ImmediatelyFast-* chat_heads-* chatanimation-* Controlling-* InvMove-* notenoughanimations-* skinlayers3d-* sound-physics-remastered-* sounds-* MouseTweaks-* modelfix-* lambdynamiclights-* libIPN-* Searchables-* CutThrough-* voxy-* roxy-*'
# Config paths that are per player, per machine or per world, never shipped (regex on the path under config/).
CFG_SKIP='^(DistantHorizons\.toml$|sodium-options\.json$|jei/world/|resourceful-config-web\.json$|libipn/|crash_assistant/|fml\.toml$|iris\.properties$|fabric/indigo-renderer\.properties$|invmove/unrecognized\.json$)'

log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }
notify() { command -v notify-send >/dev/null && notify-send "kolkov-pack" "$1"; log "$1"; }
command -v packwiz >/dev/null || PATH="$HOME/go/bin:$PATH"
command -v packwiz >/dev/null || { notify "packwiz not found, nothing synced"; exit 1; }

cd "$REPO" || { notify "repo $REPO missing"; exit 1; }
git pull -q --ff-only || { notify "git pull failed, nothing synced"; exit 1; }
[ -f "$MC/packwiz.json" ] || { notify "this instance never ran the pack updater (Pre-launch command missing?), nothing synced"; exit 1; }

shopt -s nullglob
jars=("$MC"/mods/*.jar)
[ "${#jars[@]}" -ge 20 ] || { notify "only ${#jars[@]} mods in the instance, looks wrong, nothing synced"; exit 1; }

# Work out what changed since the last update. Output lines: ADD <jar path> | DEL <repo path> | CFG <config path>
changes=$(python3 - "$MC" "$REPO" "$CFG_SKIP" <<'PY'
import hashlib, json, os, re, sys
mc, repo, skip = sys.argv[1], sys.argv[2], re.compile(sys.argv[3])
cache = json.load(open(os.path.join(mc, "packwiz.json")))["cachedFiles"]
def sha256(p):
    h = hashlib.sha256()
    with open(p, "rb") as f:
        for b in iter(lambda: f.read(1 << 20), b""): h.update(b)
    return h.hexdigest()
installed = {}  # installed file name in mods/ -> repo path that put it there
for key, v in cache.items():
    loc = v.get("cachedLocation") or key
    if loc.startswith("mods/"): installed[os.path.basename(loc)] = key
    elif key.startswith("config/"): pass
# files the repo has now, by installed file name
inrepo = set()
for f in os.listdir(os.path.join(repo, "mods")):
    p = os.path.join(repo, "mods", f)
    if f.endswith(".pw.toml"):
        m = re.search(r'^filename = ["\'](.*)["\']$', open(p).read(), re.M)
        if m: inrepo.add(m.group(1))
    elif f.endswith(".jar"): inrepo.add(f)
here = {f for f in os.listdir(os.path.join(mc, "mods")) if f.endswith(".jar")}
for f in sorted(here - set(installed) - inrepo):
    print("ADD", os.path.join(mc, "mods", f))
for f in sorted(set(installed) - here):
    key = installed[f]
    if os.path.exists(os.path.join(repo, key)): print("DEL", key)
cfg = os.path.join(mc, "config")
for d, _, fs in os.walk(cfg):
    for f in fs:
        rel = os.path.relpath(os.path.join(d, f), cfg)
        if skip.search(rel): continue
        v = cache.get("config/" + rel)
        p = os.path.join(d, f)
        if v and v["hash"]["type"] == "sha256" and v["hash"]["value"] == sha256(p): continue
        if not v and os.path.exists(os.path.join(repo, "config", rel)) and \
           sha256(os.path.join(repo, "config", rel)) == sha256(p): continue
        print("CFG", rel)
PY
) || { notify "could not read the instance's packwiz.json, nothing synced"; exit 1; }

added=(); removed=()
declare -A prism
for f in "$MC"/mods/.index/*.pw.toml; do prism["$(sed -n 's/^filename = ["'\'']\(.*\)["'\'']$/\1/p' "$f")"]="$f"; done
ndel=$(grep -c '^DEL ' <<<"$changes")
nmods=$(ls mods | wc -l)
[ "$ndel" -le $(( nmods / 3 )) ] || { notify "would remove $ndel mods, looks wrong, nothing synced"; exit 1; }

while read -r kind path; do
  case "$kind" in
    ADD)
      fn=$(basename "$path")
      if [ -n "${prism[$fn]:-}" ]; then
        cp "${prism[$fn]}" "mods/$(basename "${prism[$fn]}")"
      else
        # Not from Prism's browser: look the file up on Modrinth by hash, else ship the jar as is
        # (packwiz curseforge detect below turns CurseForge jars into links).
        sha=$(sha1sum "$path" | cut -d' ' -f1)
        ids=$(curl -sf "https://api.modrinth.com/v2/version_file/$sha?algorithm=sha1" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["project_id"], d["id"])' 2>/dev/null)
        if [ -n "$ids" ]; then packwiz modrinth add --project-id "${ids% *}" --version-id "${ids#* }" -y >/dev/null
        else cp "$path" mods/; fi
      fi
      added+=("$fn") ;;
    DEL)
      rm -f "$path"; removed+=("$(basename "$path")") ;;
    CFG)
      mkdir -p "config/$(dirname "$path")"; cp "$MC/config/$path" "config/$path" ;;
  esac
done <<<"$changes"

# CurseForge mods whose authors block third-party downloads stay plain jars (see tools/jar-only.txt):
# a link to them would stop every friend's update. Hide them from detect, then put them back.
hold=$(mktemp -d)
while read -r g; do
  [[ -z $g || $g == \#* ]] && continue
  for f in mods/$g; do mv "$f" "$hold/"; done
done < tools/jar-only.txt
ls mods/*.jar >/dev/null 2>&1 && packwiz curseforge detect >/dev/null 2>&1
mv "$hold"/*.jar mods/ 2>/dev/null; rmdir "$hold"

# Sides: client-only mods stay off the server.
for f in mods/*.pw.toml; do
  fn=$(sed -n 's/^filename = ["'\'']\(.*\)["'\'']$/\1/p' "$f")
  for g in $CLIENT_ONLY; do
    # shellcheck disable=SC2053
    if [[ $fn == $g ]]; then sed -i "s/^side = .*/side = \"client\"/" "$f"; break; fi
  done
done

packwiz refresh >/dev/null || { notify "packwiz refresh failed, nothing pushed"; git checkout -q -- .; git clean -qfd mods config; exit 1; }

git add -A
git diff --cached --quiet && exit 0
msg="Sync from Prism"
[ "${#added[@]}" -gt 0 ] && msg="$msg: added ${added[*]}"
[ "${#removed[@]}" -gt 0 ] && msg="$msg; removed ${removed[*]}"
[ "$msg" = "Sync from Prism" ] && msg="Sync from Prism: configs"
git commit -q -m "${msg:0:200}" && { git push -q || { git pull -q --rebase && git push -q; }; } && notify "pushed: ${msg:0:150}" || notify "commit or push failed"
