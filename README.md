# zushru's rice

This is my CachyOS + KDE Plasma setup, with Noctalia and Umbriel. It's mostly
dotfiles, theming, wallpapers, cursor themes and fonts so I can get a fresh
install back to the same look and feel.

The files I back up live in `home/`, using the same paths they have in `$HOME`.
`./sync.sh` copies them from this machine, refreshes the package lists, commits
and pushes. `./restore.sh` puts them back on a new install.

## Layout

| Path | What it's for |
| --- | --- |
| `home/` | Backed-up files, same layout as `$HOME` |
| `paths.txt` | List of paths to sync/restore |
| `sync.sh` | Copy `$HOME` into `home/`, update packages, commit and push |
| `restore.sh` | Copy `home/` back to `$HOME` and print the package install commands |
| `.rsync-excludes` | Files rsync should skip in both directions |
| `packages/` | Installed pacman, AUR and Flatpak packages |

## What's in here

The full list is in `paths.txt`. Roughly:

- Shell and git: bash, zsh, fish, `.gitconfig`
- Terminal/CLI: kitty, tmux theme, Konsole, bat, btop, fastfetch, micro, Neovim
- Editors: Kate (including external tools), micro, Neovim
- KDE: the main Plasma/KWin rc files, panel and applet layout, shortcuts,
  power settings, splash and lock screen, Dolphin/Kate/Ark/Gwenview and
  PartitionManager configs, Baloo file info, activity favorites, System
  Monitor page, Dolphin places, menus, mimeapps and user dirs
- Theming: Noctalia settings and the KWin active-window script, Umbriel,
  Luciole, my `noctalia-cursor` scripts and base cursor theme, GTK 3/4, Qt
  5/6, xsettingsd, fontconfig, Papirus folders, the Catppuccin look-and-feel
  and Aurorae decoration, color schemes, fonts, and the `~/.icons` cursor
  symlink
- Wallpapers and `.face`
- Local scripts (`ac-power-mode.sh`, `pwr`, `plfix`), the systemd user unit
  for the power mode watcher, and autostart entries
- App configs: OpenCode UI and themes, Codex `config.toml`, Claude Server
  Commander `config.json`, and the GitHub CLI `config.yml`

## What I don't back up

- Secrets and credentials: `~/.config/opencode/service.json`,
  `~/.local/state/opencode/`, `~/.config/gh/hosts.yml`, `~/.config/kdeconnect/`
  (device keys), `~/.config/antigravity/`, `~/.config/Antigravity/`,
  `~/.gemini/`, `~/.config/libaccounts-glib/`, and
  `~/.local/share/org.localsend.localsend_app/` (LocalSend has its device
  private key in there).
- App data and caches: `.config/Codex`, `.config/net.imput.helium`,
  `.config/heroic`, `.config/manicode`, `.config/obsidian`,
  `.config/libreoffice`, `.config/spotify`, `.config/faugus-launcher`,
  `.config/go`, `.config/Kitware`, `.config/Nexora`, `.cache`, and
  `~/.local/share/opencode`.
- Shell history and `.wget-hsts`.
- KDE runtime state under `~/.local/state` (except the Noctalia settings),
  `kconf_updaterc`, session data and the dconf binary database.
- `~/.local/bin/gh` (it's a 41 MB binary) and the `pio`/`platformio`
  symlinks. Install those again instead.
- Junk rsync skips inside folders I do back up: `.uuid`, `*.bak*`,
  `icon-theme.cache`, micro's `syntax/`/`backups/`/`buffers/`, GTK
  `bookmarks`, SQLite files, and so on. Those patterns are in
  `.rsync-excludes`.

This repo is public, so don't put tokens, passwords or private keys in it.
`.rsync-excludes` and `.gitignore` already skip common credential filenames
like `service.json`, `auth.json`, `credentials.json`, `device-key.json`,
`hosts.yml`, `*.pem` and `*.key`.

## Backing up

You need `git`, `rsync` and push access to
<https://github.com/zushru/rice>.

```bash
cd ~/Projects/rice
./sync.sh
```

`sync.sh` copies everything listed in `paths.txt` from `$HOME` to `home/`.
It deletes files from backed-up folders when they're gone from `$HOME`,
updates the lists in `packages/`, commits, pulls in any remote changes and
pushes to `main`.

Handy flags:

```bash
./sync.sh --dry-run          # see what would change first
./sync.sh --no-commit        # copy files, don't commit
./sync.sh --no-push          # commit locally, skip the push
./sync.sh -m "my message"    # custom commit message
```

If I want to back up something new, I add its path relative to `$HOME` to
`paths.txt`.

I also have this cron line as an option for automatic backups:

```cron
*/30 * * * * cd $HOME/Projects/rice && ./sync.sh >> $HOME/.local/state/rice-sync.log 2>&1
```

### Git authentication

No credentials are stored here. On a new machine, log in to GitHub first, for
example with `gh auth login`, which sets up git's credential helper. A PAT in
a credential helper or an SSH remote works too:

```bash
git config --global credential.helper store   # then push once and enter a PAT
# or
git remote set-url origin git@github.com:zushru/rice.git
```

`~/.config/gh/hosts.yml` and the `gh` binary aren't in the repo. If you
restore on a new machine, install `gh` or put it at `~/.local/bin/gh` (the
backed-up `.gitconfig` points there), then run `gh auth login`.

## Restoring

```bash
git clone https://github.com/zushru/rice.git ~/Projects/rice
cd ~/Projects/rice
./restore.sh --dry-run    # preview
./restore.sh              # copy missing files, skip anything that exists
./restore.sh --force      # overwrite existing files
```

`--force` saves whatever it overwrites to
`~/.local/state/rice-backups/<timestamp>/`, so you can put it back if something
goes wrong.

Then install packages. `restore.sh` prints these commands at the end too:

```bash
xargs -r sudo pacman -S --needed < packages/pacman-explicit.txt
xargs -r yay -S --needed < packages/pacman-aur.txt
xargs -r flatpak install -y --app flathub < packages/flatpak-apps.txt
```

The pacman list already has `noctalia`, `umbriel`, `luciole`, `yay` and the
rest of the CachyOS packages. The AUR list is empty on this machine. Fonts and
wallpapers are restored as files, so you don't need extra font packages.
Noctalia handles the dynamic theming, bar and widgets, including the cursor
plugin that uses `noctalia-cursor`.

Log out and back in (or restart the compositor/Plasma) after restoring.
