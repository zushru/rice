#!/usr/bin/env bash
# Apply the configuration stored in ./home to $HOME.
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
HOME_DIR="${HOME:?HOME is not set}"
FORCE=0
DRY_RUN=0
BACKUP_ROOT="${XDG_STATE_HOME:-$HOME_DIR/.local/state}/rice-backups"
STAMP="$(date +%Y%m%d-%H%M%S)"

usage() {
  cat <<'EOF'
Usage: ./restore.sh [options]

Copies files from ./home into $HOME. Existing files are skipped unless
--force is given; with --force they are first backed up to
~/.local/state/rice-backups/<timestamp>/. Package lists are never installed
automatically; the commands to do so are printed at the end.

Options:
  -f, --force          Overwrite existing files (old files are backed up first)
  -n, --dry-run        Show what would be copied, make no changes
  -h, --help           Show this help
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -f|--force)   FORCE=1 ;;
    -n|--dry-run) DRY_RUN=1 ;;
    -h|--help)    usage; exit 0 ;;
    *) echo "error: unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

command -v rsync >/dev/null 2>&1 || { echo "error: rsync is required" >&2; exit 1; }
[[ -f "$REPO_DIR/paths.txt" ]] || { echo "error: paths.txt not found in $REPO_DIR" >&2; exit 1; }

rsync_opts=(-a --mkpath --exclude-from="$REPO_DIR/.rsync-excludes")
if (( DRY_RUN )); then
  rsync_opts+=(--dry-run --itemize-changes)
fi

echo "==> Restoring configuration into $HOME_DIR"
restored=0
skipped=0
while IFS= read -r line || [[ -n "$line" ]]; do
  line="${line%$'\r'}"
  line="${line%%#*}"
  line="${line%"${line##*[![:space:]]}"}"
  [[ -z "$line" ]] && continue

  src="$REPO_DIR/home/$line"
  dst="$HOME_DIR/$line"

  # Not present in the backup (e.g. never created on the machine that ran sync).
  if [[ ! -e "$src" && ! -L "$src" ]]; then
    continue
  fi

  if [[ -e "$dst" || -L "$dst" ]]; then
    if (( ! FORCE )); then
      printf '  skip  %s (already exists)\n' "$line"
      skipped=$((skipped + 1))
      continue
    fi
    if (( ! DRY_RUN )); then
      backup_dir="$BACKUP_ROOT/$STAMP/$(dirname -- "$line")"
      mkdir -p -- "$backup_dir"
      cp -a -- "$dst" "$backup_dir/"
    fi
  fi

  if [[ -d "$src" && ! -L "$src" ]]; then
    printf '  dir   %s\n' "$line"
    if (( ! DRY_RUN )); then
      mkdir -p -- "$dst"
    fi
    rsync "${rsync_opts[@]}" -- "$src/" "$dst/"
  else
    printf '  file  %s\n' "$line"
    if (( ! DRY_RUN )); then
      mkdir -p -- "$(dirname -- "$dst")"
    fi
    rsync "${rsync_opts[@]}" -- "$src" "$dst"
  fi
  restored=$((restored + 1))
done < "$REPO_DIR/paths.txt"

echo "==> Restored $restored paths, skipped $skipped existing paths"
if (( DRY_RUN )); then
  echo "    (dry run: nothing was written)"
fi
if (( skipped > 0 && ! FORCE )); then
  echo "    Re-run with --force to overwrite the skipped paths."
fi
if [[ -d "$BACKUP_ROOT/$STAMP" ]]; then
  echo "    Previous files were backed up to $BACKUP_ROOT/$STAMP"
fi

cat <<EOF

To reinstall packages (review the lists first):
  xargs -r sudo pacman -S --needed < "$REPO_DIR/packages/pacman-explicit.txt"
  xargs -r yay -S --needed < "$REPO_DIR/packages/pacman-aur.txt"
  xargs -r flatpak install -y --app flathub < "$REPO_DIR/packages/flatpak-apps.txt"

Log out and back in (or restart the compositor / Plasma) to apply theme changes.
EOF
