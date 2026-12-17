#!/usr/bin/env bash
# kolkov-pack: push the mods and configs of a Prism instance to this repo.
# Prism runs it as the instance's post-exit command; it uses $INST_MC_DIR, which Prism sets.
# Manual run: INST_MC_DIR=/path/to/instance/minecraft prism-sync.sh
set -uo pipefail

REPO="${KOLKOV_REPO:-$HOME/kolkov-pack}"
MC="${INST_MC_DIR:?run from Prism, or set INST_MC_DIR}"
LOG="$REPO/../kolkov-sync.log"
# Client-only mods: kept off the server. Same list the server uses.
CLIENT_ONLY='sodium-* iris-* Essential_* xaerominimap-* xaeroworldmap-* entityculling-* dynamic-fps-* ImmediatelyFast-* chat_heads-* chatanimation-* Controlling-* InvMove-* notenoughanimations-* skinlayers3d-* sound-physics-remastered-* sounds-* MouseTweaks-* modelfix-* lambdynamiclights-* libIPN-* DistantHorizons-* Searchables-* CutThrough-* voxy-* roxy-*'
# Config files that are per player or per world, never shipped.
CFG_SKIP=(--exclude 'jei/world/' --exclude 'resourceful-config-web.json' --exclude 'libipn/' --exclude 'crash_assistant/')

log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }
notify() { command -v notify-send >/dev/null && notify-send "kolkov-pack" "$1"; log "$1"; }
command -v packwiz >/dev/null || PATH="$HOME/go/bin:$PATH"
command -v packwiz >/dev/null || { notify "packwiz not found, nothing synced"; exit 1; }

cd "$REPO" || { notify "repo $REPO missing"; exit 1; }
git pull -q --ff-only || { notify "git pull failed, nothing synced"; exit 1; }

shopt -s nullglob
jars=("$MC"/mods/*.jar)
[ "${#jars[@]}" -ge 20 ] || { notify "only ${#jars[@]} mods in the instance, looks wrong, nothing synced"; exit 1; }

# filename -> pack file, for every mod already in the pack
declare -A inpack
for f in mods/*.pw.toml; do inpack["$(sed -n 's/^filename = ["'\'']\(.*\)["'\'']$/\1/p' "$f")"]="$f"; done
for f in mods/*.jar; do inpack["$(basename "$f")"]="$f"; done
# filename -> Prism metadata, for mods installed from Prism's Modrinth/CurseForge browser
declare -A prism
for f in "$MC"/mods/.index/*.pw.toml; do prism["$(sed -n 's/^filename = ["'\'']\(.*\)["'\'']$/\1/p' "$f")"]="$f"; done

declare -A want
added=(); removed=()
for j in "${jars[@]}"; do
  fn=$(basename "$j"); want["$fn"]=1
  [ -n "${inpack[$fn]:-}" ] && continue
  if [ -n "${prism[$fn]:-}" ]; then
    cp "${prism[$fn]}" "mods/$(basename "${prism[$fn]}")"
  else
    # Not from Prism's browser: look the file up on Modrinth by hash, else ship the jar as is
    # (packwiz curseforge detect below turns CurseForge jars into links).
    sha=$(sha1sum "$j" | cut -d' ' -f1)
    ids=$(curl -sf "https://api.modrinth.com/v2/version_file/$sha?algorithm=sha1" | python3 -c 'import json,sys; d=json.load(sys.stdin); print(d["project_id"], d["id"])' 2>/dev/null)
    if [ -n "$ids" ]; then packwiz modrinth add --project-id "${ids% *}" --version-id "${ids#* }" -y >/dev/null
    else cp "$j" mods/; fi
  fi
  added+=("$fn")
done
for fn in "${!inpack[@]}"; do
  [ -n "${want[$fn]:-}" ] && continue
  rm -f "${inpack[$fn]}"; removed+=("$fn")
done
# Safety: never strip the pack because of a half-loaded folder.
[ "${#removed[@]}" -le $(( ${#inpack[@]} / 3 )) ] || { git checkout -q -- mods; git clean -qfd mods; notify "would remove ${#removed[@]} mods, looks wrong, nothing synced"; exit 1; }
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

rsync -a --delete "${CFG_SKIP[@]}" "$MC"/config/ config/
packwiz refresh >/dev/null || { notify "packwiz refresh failed, nothing pushed"; exit 1; }

git add -A
git diff --cached --quiet && exit 0
msg="Sync from Prism"
[ "${#added[@]}" -gt 0 ] && msg="$msg: added ${added[*]}"
[ "${#removed[@]}" -gt 0 ] && msg="$msg; removed ${removed[*]}"
[ "$msg" = "Sync from Prism" ] && msg="Sync from Prism: configs"
git commit -q -m "${msg:0:200}" && git push -q && notify "pushed: ${msg:0:150}" || notify "commit or push failed"
