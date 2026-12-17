#!/usr/bin/env bash
# kolkov-pack maintainer setup (Linux). Run once:
#   bash <(curl -sL https://raw.githubusercontent.com/Switz-000/kolkov-pack/main/tools/install.sh)
set -euo pipefail
REPO="$HOME/kolkov-pack"
BIN="$HOME/.local/bin/kolkov-sync"

need() { command -v "$1" >/dev/null; }
need git || { echo "Install git first (sudo pacman -S git)"; exit 1; }
need rsync || { echo "Install rsync first (sudo pacman -S rsync)"; exit 1; }
if ! need packwiz && [ ! -x "$HOME/go/bin/packwiz" ]; then
  need go || { echo "Installing Go to build packwiz (asks for your password)"; sudo pacman -S --needed go; }
  go install github.com/packwiz/packwiz@latest
fi

if [ ! -d "$REPO/.git" ]; then git clone https://github.com/Switz-000/kolkov-pack.git "$REPO"
else
  # An existing copy may be behind GitHub (then the push test below would fail). Bring it up to
  # date; anything half-done from an old sync is dropped, GitHub has the real state.
  git -C "$REPO" fetch -q origin
  git -C "$REPO" checkout -q main
  git -C "$REPO" reset -q --hard origin/main
  git -C "$REPO" clean -qfd
fi
git -C "$REPO" config user.name "Switz-000"
git -C "$REPO" config user.email "68718458+Switz-000@users.noreply.github.com"

mkdir -p "$(dirname "$BIN")"
# A small wrapper, so fixes to tools/prism-sync.sh in the repo apply without reinstalling.
printf '#!/usr/bin/env bash\ngit -C "%s" pull -q --ff-only\nexec bash "%s/tools/prism-sync.sh" "$@"\n' "$REPO" "$REPO" > "$BIN"
chmod +x "$BIN"

if ! err=$(git -C "$REPO" push --dry-run -q 2>&1); then
  echo
  echo "Test push to GitHub failed. Git said:"
  echo "$err" | sed 's/^/  /'
  echo
  if echo "$err" | grep -qiE 'authentication|credential|could not read username|permission denied|403'; then
    echo "Push isn't set up yet. Easiest: sudo pacman -S github-cli; gh auth login; gh auth setup-git"
  else
    echo "Push access looks fine; the error above is the real problem."
  fi
  echo "Then run this installer again (bash $REPO/tools/install.sh)."
  exit 1
fi

echo
echo "Done. In Prism: your instance → Edit → Settings → Custom commands → tick Custom commands,"
echo "and set Post-exit command to:"
echo
echo "  $BIN"
echo
echo "Keep the Pre-launch command (the pack updater) set as well: the sync pushes only what you changed"
echo "since the last update, and refuses to run if this instance was never updated."
echo "After every game session, mods you added or removed and configs you changed are pushed to GitHub."
echo "Log: $HOME/kolkov-sync.log"
