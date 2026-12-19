#!/usr/bin/env bash
# Back up the configuration listed in paths.txt from $HOME into this repo,
# refresh the package lists, commit and push to GitHub.
set -euo pipefail

REPO_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
HOME_DIR="${HOME:?HOME is not set}"
BRANCH="${RICE_BRANCH:-main}"
PUSH=1
NO_COMMIT=0
DRY_RUN=0
MESSAGE=""

usage() {
  cat <<'EOF'
Usage: ./sync.sh [options]

Copies every path in paths.txt from $HOME into ./home, refreshes the package
lists in ./packages, commits all changes and pushes to origin.

Options:
  -n, --dry-run        Show what would be copied, make no changes
  -c, --no-commit      Copy files but do not commit or push
  -p, --no-push        Commit locally but do not push
  -m, --message MSG    Use a custom commit message
  -h, --help           Show this help

Environment:
  RICE_BRANCH          Remote branch to push to (default: main)
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    -n|--dry-run)  DRY_RUN=1 ;;
    -c|--no-commit) NO_COMMIT=1 ;;
    -p|--no-push)  PUSH=0 ;;
    -m|--message)
      [[ $# -ge 2 ]] || { echo "error: $1 needs an argument" >&2; exit 2; }
      MESSAGE="$2"
      shift
      ;;
    -h|--help) usage; exit 0 ;;
    *) echo "error: unknown option: $1" >&2; usage >&2; exit 2 ;;
  esac
  shift
done

command -v rsync >/dev/null 2>&1 || { echo "error: rsync is required" >&2; exit 1; }
command -v git   >/dev/null 2>&1 || { echo "error: git is required" >&2; exit 1; }

if [[ ! -f "$REPO_DIR/paths.txt" ]]; then
  echo "error: paths.txt not found in $REPO_DIR" >&2
  exit 1
fi

rsync_opts=(-a --mkpath --exclude-from="$REPO_DIR/.rsync-excludes")
if (( DRY_RUN )); then
  rsync_opts+=(--dry-run --itemize-changes)
fi

echo "==> Syncing configuration from $HOME_DIR"
synced=0
while IFS= read -r line || [[ -n "$line" ]]; do
  # Trim carriage returns / trailing whitespace and skip comments/blanks.
  line="${line%$'\r'}"
  line="${line%%#*}"
  line="${line%"${line##*[![:space:]]}"}"
  [[ -z "$line" ]] && continue

  src="$HOME_DIR/$line"
  dst="$REPO_DIR/home/$line"

  if [[ -L "$src" || -f "$src" ]]; then
    printf '  file  %s\n' "$line"
    if (( ! DRY_RUN )); then
      mkdir -p -- "$(dirname -- "$dst")"
    fi
    rsync "${rsync_opts[@]}" -- "$src" "$dst"
  elif [[ -d "$src" ]]; then
    printf '  dir   %s\n' "$line"
    if (( ! DRY_RUN )); then
      mkdir -p -- "$dst"
    fi
    rsync "${rsync_opts[@]}" --delete -- "$src/" "$dst/"
  else
    printf '  skip  %s (not found)\n' "$line" >&2
    continue
  fi
  synced=$((synced + 1))
done < "$REPO_DIR/paths.txt"

echo "==> Synced $synced paths"

if (( DRY_RUN )); then
  echo "==> Dry run only; no files or commits were changed"
  exit 0
fi

# Refresh package lists (best effort; ignored if tools are missing).
mkdir -p -- "$REPO_DIR/packages"
if command -v pacman >/dev/null 2>&1; then
  pacman -Qqe > "$REPO_DIR/packages/pacman-explicit.txt" || true
  pacman -Qqm > "$REPO_DIR/packages/pacman-aur.txt" || true
  printf '==> Updated packages/pacman-explicit.txt (%s) and packages/pacman-aur.txt (%s)\n' \
    "$(wc -l < "$REPO_DIR/packages/pacman-explicit.txt")" \
    "$(wc -l < "$REPO_DIR/packages/pacman-aur.txt")"
fi
if command -v flatpak >/dev/null 2>&1; then
  flatpak list --app --columns=application 2>/dev/null | sort -u \
    > "$REPO_DIR/packages/flatpak-apps.txt" || true
fi

cd -- "$REPO_DIR"

if (( NO_COMMIT )); then
  git status --short
  echo "==> Skipping commit and push (--no-commit)"
  exit 0
fi

git add --all

# Fall back to a repo-local identity if none is configured on this machine.
if ! git config user.name >/dev/null 2>&1; then
  git config user.name "zushru"
fi
if ! git config user.email >/dev/null 2>&1; then
  git config user.email "246923923+zushru@users.noreply.github.com"
fi

if git diff --cached --quiet; then
  echo "==> No configuration changes to commit"
else
  if [[ -z "$MESSAGE" ]]; then
    HOSTNAME_SHORT="$(hostname -s 2>/dev/null || hostname)"
    MESSAGE="backup: ${HOSTNAME_SHORT} $(date '+%Y-%m-%d %H:%M:%S %Z')"
  fi
  git commit -m "$MESSAGE"
  echo "==> Committed: $MESSAGE"
fi

if (( ! PUSH )); then
  echo "==> Skipping push (--no-push)"
  exit 0
fi

# Rebase on top of any changes pushed from another machine before pushing.
if git ls-remote --exit-code --heads origin "$BRANCH" >/dev/null 2>&1; then
  git pull --rebase --autostash origin "$BRANCH"
fi

git push -u origin "$BRANCH"
echo "==> Pushed to origin/$BRANCH"
