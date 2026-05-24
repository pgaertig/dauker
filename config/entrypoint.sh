#!/bin/bash
# In-container entrypoint for Dauker. Runs as the host-mapped user.
set -e

# Visual marker: terminal title (OSC 2) — only when attached to a TTY.
if [[ -t 1 ]]; then
  printf '\033]2;dauker: %s\007' "${PWD}"
fi

# Wire the bash rc so interactive shells get the prompt prefix.
export BASH_ENV=/etc/dauker.bashrc
export PROMPT_COMMAND="${PROMPT_COMMAND:-}"

# asdf availability check (warn-and-continue).
if [[ -d "${HOME}/.asdf" ]] && [[ -r "${HOME}/.asdf/asdf.sh" ]]; then
  # shellcheck disable=SC1091
  . "${HOME}/.asdf/asdf.sh" 2>/dev/null || true
elif [[ -d "${HOME}/.asdf" ]]; then
  export PATH="${HOME}/.asdf/shims:${HOME}/.asdf/bin:${PATH}"
else
  echo "[dauker] note: ~/.asdf not mounted — project language runtimes unavailable" >&2
fi

# Image freshness check — compare installed Claude CLI with latest on npm.
# Best-effort; never blocks. Skipped if --version output unparseable.
if [[ "${DAUKER_SKIP_VERSION_CHECK:-0}" != "1" ]] && [[ "${1:-}" == "claude" ]]; then
  installed=$(claude --version 2>/dev/null | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1 || true)
  latest=$(timeout 3 npm view @anthropic-ai/claude-code version 2>/dev/null || true)
  if [[ -n "$installed" && -n "$latest" && "$installed" != "$latest" ]]; then
    echo "[dauker] Claude CLI ${installed} (image)  →  ${latest} available. Run: dauker build" >&2
  fi
fi

exec "$@"
