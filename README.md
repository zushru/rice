# zushru's rice

My CachyOS + KDE Plasma / Noctalia / Umbriel desktop setup: dotfiles, theming,
wallpapers, cursor themes and fonts.

Everything is stored as plain files under `home/`, mirroring `$HOME`.
`sync.sh` backs up this machine into the repo and pushes to GitHub;
`restore.sh` applies the backup on a fresh install.

## Repository layout

| Path | Purpose |
| --- | --- |
| `home/` | Files as they live in `$HOME` (1:1 mirror of the paths in `paths.txt`) |
| `paths.txt` | Manifest of everything backed up / restored |
| `sync.sh` | Copy `$HOME` → `home/`, refresh package lists, commit, push |
| `restore.sh` | Copy `home/` → `$HOME` (backs up overwritten files), print package commands |
| `.rsync-excludes` | Runtime files and secrets ignored in both directions |
| `packages/` | `pacman -Qqe`, `pacman -Qqm` and Flatpak app lists |

## What's backed up

- **Shell:** `.bashrc`, `.bash_profile`, `.bash_logout`, `.zshrc`, `.gitconfig`, fish (`config.fish`, `rice.fish`, colours, variables)
- **Terminal / CLI:** kitty (`kitty.conf`, current theme, generated theme), tmux theme, Konsole color scheme/profile, bat, btop, fastfetch (config, face art, theme), micro (settings, colourschemes, bindings), Neovim (`lua/matugen.lua`)
- **Editors:** Kate (config + external tools), micro, Neovim
- **KDE Plasma:** `kdeglobals`, `kwinrc`, `kwinoutputconfig.json`, panels/applets (`plasma-org.kde.plasma.desktop-appletsrc`), shortcuts, powerdevil, ksplash, kscreenlocker, Dolphin/Kate/Ark/Gwenview/PartitionManager configs, Baloo file-info settings, activity favorites, System Monitor page, Dolphin places, menus, user-dirs, mimeapps
- **Theme engine:** Noctalia settings (`~/.local/state/noctalia/settings.toml`, `kwin-active-window.js`), Umbriel compositor (`config.toml`, `noctalia.toml`), Luciole, custom `noctalia-cursor` recolouring scripts + base cursor theme
- **GTK / Qt:** GTK 3 & 4 (settings, colours, window decorations, assets), Qt 5/6 colour schemes, Qt Project settings, xsettingsd, fontconfig, Papirus folders, `~/.icons` cursor symlink
- **Plasma theming:** look-and-feel (`Catppuccin-Mocha-Blue`), Aurorae decorations (`CatppuccinMocha-Classic`), colour schemes, Papirus cursor theme (`catppuccin-mocha-lavender-cursors`)
- **Fonts:** `~/.local/share/fonts` (JetBrainsMono Nerd Font, Inter, Source Code Pro, Ubuntu)
- **Wallpapers:** `~/Pictures/Wallpapers`
- **Avatar:** `.face`
- **Local scripts & user services:** `~/.local/bin` scripts (`ac-power-mode.sh`, `pwr`, `plfix`), systemd user units (`~/.config/systemd/user`, e.g. `ac-power-mode.service`), autostart entries
- **Other configs:** OpenCode UI (`cli.json` + themes), Codex (`config.toml` only), Claude Server Commander (`config.json`), GitHub CLI (`~/.config/gh/config.yml` only)

## Not backed up (on purpose)

- `~/.config/opencode/service.json` and `~/.local/state/opencode/` — local opencode service password/token
- `~/.config/gh/hosts.yml` — GitHub CLI OAuth tokens
- `~/.config/kdeconnect/` — device TLS keys
- `~/.config/antigravity/`, `~/.config/Antigravity/`, `~/.gemini/` — Antigravity/Gemini app data and credentials
- `~/.config/libaccounts-glib/` — account database
- `~/.local/share/org.localsend.localsend_app/` — LocalSend device private key and transfer history
- Browser and app data/caches: `.config/Codex`, `.config/net.imput.helium`, `.config/heroic`, `.config/manicode`, `.config/obsidian`, `.config/libreoffice`, `.config/spotify`, `.config/faugus-launcher`, `.config/go`, `.config/Kitware`, `.config/Nexora`, `.cache`, `~/.local/share/opencode`
- Shell history (`.bash_history`, fish history) and `.wget-hsts`
- KDE runtime state (`~/.local/state/*` except the Noctalia settings above), KDE migration state (`kconf_updaterc`), session data, DConf binary DB
- `~/.local/bin/gh` (41 MB binary) and the `pio`/`platformio` symlinks — reinstall them instead
- Transient/generated files inside backed-up directories (`.uuid`, `*.bak*`, `icon-theme.cache`, micro `syntax/`/`backups/`/`buffers/`, GTK `bookmarks`, SQLite files) — filtered by `.rsync-excludes`

Never put tokens, passwords or private keys in this repo — it is public.
`.rsync-excludes` and `.gitignore` both refuse common credential filenames
(`service.json`, `auth.json`, `credentials.json`, `device-key.json`, `hosts.yml`, `*.pem`, `*.key`, …).

## Syncing (backup)

Requirements: `git`, `rsync` and write access to
<https://github.com/zushru/rice> (see [Authentication](#authentication)).

```bash
cd ~/Projects/rice
./sync.sh
```

`sync.sh` copies every path in `paths.txt` from `$HOME` into `home/` (deleting
files that disappeared from backed-up directories), regenerates `packages/`,
commits with a hostname + timestamp message and pushes to `main` (rebasing on
remote changes first).

```bash
./sync.sh --dry-run          # show what would change, touch nothing
./sync.sh --no-commit        # copy files only
./sync.sh --no-push          # commit locally, don't push
./sync.sh -m "custom message"
```

To back up something new, add its path (relative to `$HOME`) to `paths.txt`.

Optional cron entry for periodic backups:

```cron
*/30 * * * * cd $HOME/Projects/rice && ./sync.sh >> $HOME/.local/state/rice-sync.log 2>&1
```

### Authentication

No credentials are stored in this repo. Before the first push, make sure git
can authenticate to GitHub — for example with `gh auth login` (which sets up
git's credential helper), a personal access token in a credential helper, or
an SSH remote:

```bash
git config --global credential.helper store   # then push once and enter a PAT
# or
git remote set-url origin git@github.com:zushru/rice.git
```

`~/.config/gh/hosts.yml` and the `gh` binary itself are not backed up. On a
fresh install, install `gh` (or place it at `~/.local/bin/gh`, which the
backed-up `.gitconfig` references) and run `gh auth login`.

## Restoring

```bash
git clone https://github.com/zushru/rice.git ~/Projects/rice
cd ~/Projects/rice
./restore.sh --dry-run    # preview
./restore.sh              # copy missing files; existing paths are skipped
./restore.sh --force      # overwrite existing files (old files backed up first)
```

With `--force`, anything being overwritten is first copied to
`~/.local/state/rice-backups/<timestamp>/`, so a bad restore can be undone.

Then install the packages (`restore.sh` prints these as well):

```bash
xargs -r sudo pacman -S --needed < packages/pacman-explicit.txt
xargs -r yay -S --needed < packages/pacman-aur.txt
xargs -r flatpak install -y --app flathub < packages/flatpak-apps.txt
```

The `pacman-explicit.txt` list already includes `noctalia`, `umbriel`,
`luciole`, `yay` and the rest of the CachyOS packages; the AUR list is empty
on this machine. Noctalia provides the dynamic theming, bar and widgets (and
the cursor plugin that uses `noctalia-cursor`). Fonts and wallpapers are
restored as files, so no font packages are needed.

Log out and back in (or restart the compositor / Plasma) to apply everything.
