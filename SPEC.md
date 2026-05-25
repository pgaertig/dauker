# Dauker — Claude Code in Docker

## Context

Run Claude Code inside a Docker container instead of installing the CLI (and its growing ecosystem of MCP servers, browsers, language toolchains) on the host. Goals:

- **Isolation**: experimental MCP servers / npm installs / `claude --dangerously-skip-permissions` runs cannot touch the host outside the explicit mounts.
- **Reproducibility**: same image, same behavior across host machines (laptop, desktop, server).
- **Convenience**: behaves like running `claude` directly — same working directory, same user, same logged-in account, GUI windows (e.g. Playwright MCP browser) appear on the host's X display.

Lives at `./dauker/` in this repo, alongside other personal infra scripts.

---

## Conversation log

This section captures the question/answer dialog driving the spec. Spec sections above are rebuilt after each answer.

### Round 1 — initial brief (user)

> Build "Dauker": script/program to run Claude in Docker. Place code in `./dauker`. Allow to mount current directory, use the same user, allow to display windows on host (e.g. Playwright MCP, host is Linux), mount local Claude settings/login session dir etc as read only. What else would you suggest?

### Round 2 — foundational choices

**Q: Container model — per-project, ephemeral, or single shared?**
A: **Per-invocation, ephemeral** (`--rm` each launch). State lives in mounted volumes / host dirs only.

**Q: How to expose host `~/.claude/`?**
A: **Full `~/.claude/` RW mount.** Container shares all Claude state with host: login, history, sessions, settings. Accepting the risk that a buggy container could corrupt host state.

**Q: Security posture default?**
A: **Default-hardened.** Drop caps, no-new-privileges, read-only rootfs except volumes. Network open.

**Q: Entrypoint language? (User drifted to toolchain topic)**
A: User redirected: **mount host `~/.asdf` read-only, container prompts user to install missing dependencies on host.** Implies: don't bake project language toolchains into the image; rely on the host's `asdf` install and `.tool-versions` files. Language for the `dauker` entrypoint itself still TBD — see Q17.

### Round 3 — image contents & networking

**Q: Where should Node (for Claude CLI) come from?**
A: **Image has Claude CLI + its Node baked in** so Claude always works. asdf mount is for *project* runtimes only. Entrypoint **checks that the asdf mount is available on start** and warns if not.

**Q: Playwright browser source?**
A: **Bake Chromium and Firefox into the image** at build time. Larger image, but instant first-run and survives volume wipes.

**Q: Host service access?**
A: **`--net=host` by default.** Maximum compatibility with how host-installed Claude already works. Accepts the network-isolation tradeoff.

**Q: Entrypoint language?**
A: **Defer.** Prototype in bash, port to Python only if it gets painful.

### Round 4 — UX, MCP, isolation posture

**Q: `--dangerously-skip-permissions` default inside Dauker?**
A: **Yes, default on.** The whole point of the container is isolation, so skip prompts by default. `dauker --safe` re-enables host-style prompting.

**Q: How to handle host MCP servers?**
A: **Reuse host `~/.claude/plugins/` as-is** (already RW-mounted). Accept the small risk of libc mismatch with native binaries.

**Q: Visual indicator you're inside Dauker?**
A: **Shell prompt prefix + terminal title prefix.** Both: `[dauker]` in the prompt when shelled in, `dauker: <cwd>` in the window title.

**Q: How is the host `dauker` command installed?**
A: **Symlink `~/.local/bin/dauker` → repo script.** `./dauker/install.sh` handles it.

### Round 5 — display, asdf failures, updates, GPU

**Q: Display server support?**
A: **X11/XWayland only.** Mount `/tmp/.X11-unix` + pass `DISPLAY`. Works under Xorg and Wayland sessions (via XWayland).

**Q: asdf-missing behavior?**
A: **Warn and continue.** Don't block startup. If a tool ends up needed, the project's command will fail with its own error.

**Q: Image update strategy?**
A: **Auto-check on launch, prompt to rebuild.** Compare image Claude CLI version vs latest npm version; if older, print a one-liner. Never auto-rebuild silently.

**Q: GPU passthrough?**
A: **On by default.** Mount `/dev/dri` if present on host; add user to `video` group inside container. Falls back gracefully if device absent.

---

## Current understanding

### Confirmed requirements

1. Code/script location: `./dauker/` in this repo.
2. Bind-mount the host's current working directory into the container at the same path.
3. Run as the host user (matching UID/GID) so files in the mount have correct ownership.
4. GUI windows render on host X server — Playwright Chromium is the primary case.
5. **Full `~/.claude/` RW mount** — shared with host.
6. **Ephemeral container** — `--rm` per launch.
7. **Default-hardened security** — drop caps, no-new-privileges, read-only rootfs except volumes. Network open. Inside the container, **`--dangerously-skip-permissions` is the default** for Claude (isolation justifies it); `dauker --safe` re-enables prompts.
8. **Toolchain split:**
   - Image contains: Debian/Ubuntu base + Node LTS + Claude Code CLI (npm-installed at build) + Chromium + Firefox + Playwright system deps + small CLI utilities (git, ripgrep, fd, jq, curl).
   - Host `~/.asdf` mounted RO at the same path for *project* runtimes.
   - Entrypoint verifies the asdf mount and **warns-and-continues** if missing — Claude still works.
9. **`--net=host` by default** — container shares host network stack.
10. **Prototype entrypoint in bash** — port to Python later only if it gets painful.
11. **Display**: X11 / XWayland only. Mount `/tmp/.X11-unix`, pass `DISPLAY`, scoped `xhost +SI:localuser:$USER`.
12. **GPU on by default**: mount `/dev/dri` if present, add user to `video` group inside container.
13. **Sidecar to host install**: Dauker assumes host already has a logged-in Claude (it shares `~/.claude/`). No standalone bootstrap path.
14. **Update flow**: on launch, entrypoint compares image's Claude CLI version to latest npm version; if older, prints a one-line "run `dauker build` to update" suggestion. Never auto-rebuilds.
15. **MCP plugins**: host `~/.claude/plugins/` reused as-is via the `~/.claude/` RW mount. Future escape hatch: `--fresh-mcp` flag if libc mismatch shows up.

### Tentative additions (my suggestions, pending user confirmation)

- **Wrapper script**: `dauker` command at `~/.local/bin/dauker` (symlink, set up by `install.sh`). Forwards args to `claude` inside container (`dauker --resume`, `dauker -p "..."`). Adds `--safe`, `--net=bridge`, `--fresh-mcp`, `--memory`, `--cpus`.
- **Default action**: container `CMD` is `claude`. `dauker` with no subcommand runs Claude immediately.
- **Persistent volume(s)** for things that *should* survive between ephemeral runs: npm/pnpm cache, bash history. (Chromium already in image; Claude state already on host mount.)
- **X11 access** via `/tmp/.X11-unix` mount + scoped `xhost +SI:localuser:$USER`.
- **Git config**: mount `~/.gitconfig` RO so commits attribute correctly.
- **SSH agent forwarding**: pass `$SSH_AUTH_SOCK` so `git push` works.
- **Resource limits**: surface `--memory` / `--cpus` flags.
- **Visual marker**: container's bash sets `PS1` prefix `[dauker]` and emits OSC 2 to set terminal title `dauker: <cwd>`. Title is also set before exec'ing `claude` so it shows during the Claude session.

---

## Open questions

All resolved through Rounds 2–5. Summary:

| # | Topic | Resolution |
|---|---|---|
| A1 | Image layering | Single image, Chromium + Firefox baked in |
| A2 | Container model | Ephemeral, `--rm` per invocation |
| A3 | Sidecar vs standalone | Sidecar — assumes host has logged-in Claude |
| A17 | Entrypoint language | Bash prototype |
| B4 | `~/.claude/` exposure | Full RW mount |
| B5 | MCP servers | Reuse host plugins as-is; future `--fresh-mcp` escape hatch |
| C6 | Display | X11/XWayland only |
| C7 | Playwright browser | Chromium + Firefox baked into image |
| C8 | GPU | On by default (mount `/dev/dri`) |
| D9 | Auto-detect MCP in image | Moot — host plugins reused |
| D10 | Host service access | `--net=host` default |
| E11 | asdf failures | Warn and continue |
| E12 | Node source | Image-baked for Claude; asdf for project runtimes |
| F13 | Visual indicator | Prompt prefix `[dauker]` + terminal title `dauker: <cwd>` |
| F14 | Update strategy | Auto-check on launch, prompt to rebuild |
| F15 | `--dangerously-skip-permissions` | Default on; `dauker --safe` to opt out |
| F16 | Host install | Symlink `~/.local/bin/dauker` via `install.sh` |

---

## File layout

```
dauker/
  Dockerfile          # debian-slim + node + claude CLI + chromium + firefox + utils
  dauker              # host entrypoint (bash): parses args, runs `docker run ...`
  build.sh            # `docker build -t dauker:latest .`
  install.sh          # symlinks ~/.local/bin/dauker -> ./dauker
  README.md
  config/
    entrypoint.sh     # in-container init: uid/gid fixup, X auth, asdf check,
                      #   version check, prompt/title setup, exec claude
    bashrc            # in-container shell config (prompt prefix, history)
  .dockerignore
```

The container's default `CMD` is `claude` — running `dauker` (with no subcommand) launches Claude immediately, no intermediate shell or menu. `dauker shell` is an explicit opt-in to land in bash instead, for debugging.

Persistent docker volumes (created on first run):
- `dauker-npm-cache` — npm/pnpm cache
- `dauker-history`   — bash history file

Host mounts (read-only unless noted):
| Host path | Container path | Mode | Purpose |
|---|---|---|---|
| `$PWD` | same | RW | Project workdir |
| `~/.claude` | same | RW | Login, settings, sessions, plugins, history |
| `~/.asdf` | same | RO | Project language runtimes (warn-if-missing) |
| `~/.gitconfig` | same | RO | Commit attribution |
| `~/.ssh/known_hosts` | same | RO | SSH host key trust |
| `$SSH_AUTH_SOCK` | same | RW | git push over SSH |
| `/tmp/.X11-unix` | same | RW | X11 socket |
| `~/.Xauthority` | same | RO | X auth cookie |
| `/dev/dri` | same | device | GPU (if present) |

Container flags applied:
- `--rm --net=host --user $(id -u):$(id -g)`
- `--cap-drop ALL --security-opt no-new-privileges`
- `--read-only --tmpfs /tmp --tmpfs /run`
- `-e DISPLAY -e TERM -e DAUKER=1`
- `-e CLAUDE_DANGEROUSLY_SKIP_PERMISSIONS=1` (unless `--safe`)
- `--memory` / `--cpus` if user-passed

CLI surface:
```
dauker [DAUKER OPTIONS] [-- CLAUDE_ARGS...]
  --safe              re-enable Claude permission prompts
  --net=bridge        use bridge network instead of host
  --fresh-mcp         use isolated MCP plugin dir (future)
  --memory=SIZE       docker --memory passthrough
  --cpus=N            docker --cpus passthrough
  --gpu / --no-gpu    force GPU mount on/off (default: auto)
  build               rebuild image
  shell               drop into bash shell in container instead of claude
  update              alias for build
```

## Verification

End-to-end smoke test (run after first `./build.sh && ./install.sh`):

1. **Version & isolation** — `dauker --version` prints the Claude CLI version from inside the container. `cat /etc/os-release` inside `dauker shell` shows the container OS, not host.
2. **CWD mount + UID** — from a project dir, run `dauker shell`, then `pwd` matches host cwd, `touch sentinel && ls -l sentinel` shows host UID:GID. Remove sentinel.
3. **Auth reuse** — first `dauker -p "say hi"` does *not* prompt for login (uses host `~/.claude/.credentials.json`).
4. **MCP + X11** — Playwright MCP: `dauker -p "use playwright to navigate to example.com and take a screenshot"`. A Chromium window appears on the host display.
5. **GPU** — inside `dauker shell`: `ls /dev/dri` lists devices when host has them; Chromium logs do not show `--disable-gpu` warnings.
6. **Git** — `cd` into a repo with SSH origin, run `dauker shell`, `git pull` succeeds (proves SSH agent + known_hosts wiring). `git log -1 --format=%ae` after a test commit matches host gitconfig.
7. **asdf path** — `dauker shell`, then `asdf current` lists tools from host's `~/.asdf`. Move `~/.asdf` aside temporarily and confirm Dauker still launches with a warning, then restore.
8. **Update prompt** — bump `package.json` `@anthropic-ai/claude-code` to an older version, rebuild, run `dauker`; entrypoint prints the upgrade suggestion.
9. **Visual cues** — `dauker shell` prompt shows `[dauker]` prefix; terminal title shows `dauker: <cwd>`.
10. **YOLO default** — running `dauker -p "create a file foo.txt with content bar"` writes the file with no permission prompt. `dauker --safe -p "..."` prompts as normal Claude does.
