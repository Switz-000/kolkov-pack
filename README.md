# kolkov-pack

The modpack for our Create server: Minecraft 1.21.1, NeoForge 21.1.268, Create 6 + Aeronautics.

Server address: ask Switz in the group chat.

## Friends: install once, then just press Play

You need [Prism Launcher](https://prismlauncher.org/) and a Microsoft account added in it.

### Easy way: import the instance

1. Download **`kolkov-pack.zip`** from the [latest release](https://github.com/Switz-000/kolkov-pack/releases/latest). Don't unzip it.
2. In Prism: **Add Instance → Import**, pick the zip, **OK**.
3. Press **Play**. The first launch downloads every mod (about 650 MB), so it takes a few minutes. A small window shows the progress.

That's it. Every time you press Play, Prism checks this repo and downloads only what changed. You never reinstall.

The instance asks for 6 GB of RAM. If your PC has 8 GB or less, lower it in **Edit → Settings → Java → Maximum memory** (4096 MB is the lowest that's comfortable).

### Manual way (if the import doesn't work)

1. In Prism: **Add Instance → Custom**: Minecraft **1.21.1**, mod loader **NeoForge 21.1.268**.
2. Download [packwiz-installer-bootstrap.jar](https://github.com/packwiz/packwiz-installer-bootstrap/releases/latest/download/packwiz-installer-bootstrap.jar) and put it in the instance's `minecraft` folder (right-click the instance → **Folder**, then open `minecraft`; create it if it isn't there).
3. **Edit → Settings → Custom commands**, tick **Custom commands**, and set **Pre-launch command** to:

   ```
   "$INST_JAVA" -jar packwiz-installer-bootstrap.jar https://raw.githubusercontent.com/Switz-000/kolkov-pack/main/pack.toml
   ```
4. Press **Play**.

### Adding your own client mods

Mods you drop into the `mods` folder yourself (a minimap, shaders, ...) are kept. The updater only touches files that came from this pack.

### If something breaks

- "Failed to download" on first launch: just press Play again.
- Crash after an update: tell Switz. Don't delete the instance.

## Maintainer notes

The repo is a [packwiz](https://packwiz.infra.link/) pack: `mods/*.pw.toml` say where each jar is downloaded from (Modrinth or CurseForge) and its hash; `config/` is copied as is; `index.toml` lists every file with its hash. Friends' launchers read `pack.toml` from the `main` branch.

### Automatic sync from Prism (Linux)

Run once: `bash <(curl -sL https://raw.githubusercontent.com/Switz-000/kolkov-pack/main/tools/install.sh)`. It clones this repo to `~/kolkov-pack`, installs packwiz if needed and copies `tools/prism-sync.sh` to `~/.local/bin/kolkov-sync`. Set that as the instance's **Post-exit command** in Prism. After every session it pushes only what you changed since the pack updater last ran (mods you added or removed, configs you edited), so an out-of-date instance can't undo changes pushed from elsewhere. Keep the **Pre-launch command** set too; without it the sync refuses to run. Friends get it on their next Play, the server on its next start.

### Changing mods by hand, from this folder:

```
packwiz modrinth add <slug-or-url>      # add from Modrinth
packwiz curseforge add <slug-or-url>    # add from CurseForge
packwiz remove <name>
packwiz update --all                    # update everything
packwiz refresh                         # after editing config/ or a .pw.toml
git commit -am "..." && git push
```

- `side = "client"` in a `.pw.toml` keeps a mod off the server (shaders, minimaps, Sodium...). `side = "both"` is the default.
- Any `.jar` placed directly in `mods/` is shipped as is. Used for mods on CurseForge whose authors turned off third-party downloads (Butchery Compats, First Aid Enhanced): a CurseForge link to them makes every friend's update stop and ask for a manual download. They are listed in `tools/jar-only.txt` so the Prism sync never turns them into links. Add a mod there when `packwiz curseforge add` works but friends' updates then fail with "excluded from the CurseForge API".
- Minecraft and NeoForge versions live in `pack.toml`. If NeoForge changes, friends also need to change it in Prism (**Edit → Version**).
