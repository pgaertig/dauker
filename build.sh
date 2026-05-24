#!/usr/bin/env bash
# Build the dauker:latest image with build args matching the current host user.
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "$(readlink -f "$0")")" && pwd)"
cd "$SCRIPT_DIR"

HOST_USER="${HOST_USER:-$(id -un)}"
HOST_UID="${HOST_UID:-$(id -u)}"
HOST_GID="${HOST_GID:-$(id -g)}"
HOST_HOME="${HOST_HOME:-$HOME}"
TAG="${DAUKER_IMAGE:-dauker:latest}"

echo "Building $TAG for ${HOST_USER} (${HOST_UID}:${HOST_GID}), HOME=${HOST_HOME}"

# Allow forcing the legacy builder if buildx is broken (DAUKER_LEGACY_BUILD=1)
# or if buildx reports its default builder is in an error state.
if [[ "${DAUKER_LEGACY_BUILD:-0}" == "1" ]] || docker buildx ls 2>&1 | grep -q "error"; then
  echo "Using legacy builder (buildx unavailable)"
  export DOCKER_BUILDKIT=0
fi

exec docker build \
  --build-arg HOST_USER="$HOST_USER" \
  --build-arg HOST_UID="$HOST_UID" \
  --build-arg HOST_GID="$HOST_GID" \
  --build-arg HOST_HOME="$HOST_HOME" \
  -t "$TAG" \
  "$@" \
  .
