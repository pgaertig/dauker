# Dauker

> Run Claude Code in a Docker container with your host's login, your host's files, and your host's display.

Dauker wraps the [Claude Code CLI](https://docs.claude.com/en/docs/claude-code) in a hardened container. From the inside, paths and credentials look like the host; from the outside, untrusted MCP servers and `--dangerously-skip-permissions` runs can only touch what you've explicitly mounted.

## Why

- **Isolation** — experimental MCP servers, npm installs, and YOLO-mode tool calls can't escape the explicit mounts.
- **Reproducibility** — same image, same behavior across laptop / desktop / server.
- **Convenience** — current working directory mounted at the same absolute path, host login reused, Playwright's browser opens on your X display.

## Requirements

- Linux host with X11 or XWayland session
- Docker (current user in the `docker` group, or run with sudo)
- A logged-in `claude` on the host (Dauker reuses `~/.claude/`)

## Install

```sh
git clone https://github.com/<you>/dauker.git
cd dauker
./build.sh         # builds dauker:latest with your UID/username baked in
./install.sh       # symlinks ~/.local/bin/dauker -> ./dauker
```

The image build takes a few minutes (Chromium + Firefox download).

## Usage

```sh
dauker                          # launch claude in the current directory
dauker -p "summarize README"    # one-shot prompt
dauker --resume                 # resume last session
dauker shell                    # drop into a bash shell in the container
dauker build                    # rebuild image (alias: dauker update)
```

By default Dauker passes `--dangerously-skip-permissions` to Claude — the container is your sandbox. Use `dauker --safe` to re-enable normal Claude permission prompts.

### Common flags

| Flag | Effect |
|---|---|
| `--safe` | Re-enable Claude permission prompts |
| `--net=bridge` | Use docker bridge network instead of host |
| `--no-gpu` / `--gpu` | Force GPU device passthrough off/on (default: auto-detect `/dev/dri`) |
| `--memory=8g` | Pass to `docker --memory` |
| `--cpus=4` | Pass to `docker --cpus` |
| `-- ...` | Everything after `--` is forwarded verbatim to `claude` |

## How it works

Each `dauker` invocation runs an ephemeral container (`--rm`) with these mounts (all at the same absolute path on host and container — no path translation):

| Host path | Mode | Purpose |
|---|---|---|
| `$PWD` | rw | Project working directory (also `--workdir`) |
| `~/.claude` | rw | Login, settings, sessions, plugins, history |
| `~/.asdf` | ro | Project language runtimes (warn-and-continue if missing) |
| `~/.gitconfig` | ro | Commit attribution |
| `~/.ssh/known_hosts` | ro | SSH host key trust |
| `$SSH_AUTH_SOCK` | rw | `git push` over SSH |
| `/tmp/.X11-unix` | rw | X11 socket |
| `~/.Xauthority` | ro | X auth cookie |
| `/dev/dri` | device | GPU (when present) |

Container hardening: `--cap-drop ALL`, `--security-opt no-new-privileges`, `--read-only` rootfs with tmpfs for `/tmp` and `/run`. Runs as your host UID/GID so files in the workdir are owned correctly.

X11 access is granted with `xhost +SI:localuser:$USER` (scoped to your user, not a blanket `xhost +`).

## Trust model

The whole `~/.claude/` directory is **read-write** mounted, including `plugins/` and `.credentials.json`. A malicious or buggy MCP server *inside* the container can still corrupt your Claude state or read your login token. Dauker isolates the rest of your filesystem (and binaries, system packages, etc.), but not Claude state itself. If you want stricter separation, see [`SPEC.md`](SPEC.md) for the `--fresh-mcp` escape hatch (future).

## Limitations

- **Linux + X11/XWayland only.** No native Wayland, no macOS, no Windows.
- **MCP server compatibility.** Plugins built on host (native binaries) may fail in the container due to libc differences. Usually fine on glibc-on-glibc.
- **GPU.** Hardware acceleration in Chromium needs `/dev/dri` and matching `video`/`render` group GIDs.
- **Single host build.** The image is built with your host's `HOST_UID`/`HOST_GID`/`HOST_USER`/`HOST_HOME` as build args. To use on another host, rebuild there.

## License

GPL-3 — see [`LICENSE`](LICENSE).

## Spec

[`SPEC.md`](SPEC.md) contains the full design rationale and the question/answer dialog that produced it.
