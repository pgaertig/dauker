#!/usr/bin/env bash
# Symlink ~/.local/bin/dauker -> this repo's dauker script.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
TARGET="${SCRIPT_DIR}/dauker"
LINK_DIR="${HOME}/.local/bin"
LINK="${LINK_DIR}/dauker"

mkdir -p "$LINK_DIR"

if [[ -e "$LINK" || -L "$LINK" ]]; then
  current="$(readlink -f "$LINK" 2>/dev/null || true)"
  if [[ "$current" == "$(readlink -f "$TARGET")" ]]; then
    echo "Already installed: $LINK -> $TARGET"
    exit 0
  fi
  echo "Refusing to overwrite existing $LINK (current target: $current)" >&2
  exit 1
fi

ln -s "$TARGET" "$LINK"
echo "Installed: $LINK -> $TARGET"

case ":$PATH:" in
  *":$LINK_DIR:"*) ;;
  *) echo "Note: $LINK_DIR is not on \$PATH — add it to use 'dauker' from anywhere." ;;
esac
