# sbox

Sandbox scripts for Linux (bubblewrap) and macOS (sandbox-exec, arm & x64).
Run a coding assistant isolated to the current directory.

```
DIR=/path/to/sbox

alias aicode='$DIR/aicode'   # starts a coder inside a sandbox
alias sbox='$DIR/sbox'       # starts a sandboxed shell
alias claude='$DIR/claude'   # backward compat: same as `aicode claude`
alias claude-share='$DIR/claude-share'  # share ~/.claude with ~/.claudeUB
alias agy-share='$DIR/agy-share'        # share ~/.gemini with ~/.geminiUB
```

```
# Usage
aicode claude        # Claude Code in a sandbox
aicode hermes        # Hermes Agent in a sandbox
aicode agy           # Antigravity CLI in a sandbox (needs CODER_RW_AGY: ~/.gemini/ and ~/.config/antigravity/)
aicode codex         # Codex CLI in a sandbox (its own sandbox is turned off)
aicode <any-cmd>     # any command on PATH or in homebrew
claude -sl -c        # slurm via the broker for this launch (Linux): jobs run
                     # sandboxed, see SLURM.md; other args go to claude. Already
                     # the default on hosts with sbatch (ENABLE_SLURM unset)
claude -slurm-no-sandbox  # direct slurm/munge access (unsandboxed jobs,
                     # advisory network filter); both override ENABLE_SLURM
claude -local        # use a model served at localhost:8000 instead of the
                     # API; fails if nothing is serving
claude -science      # with the bio database MCP server saved from Claude
                     # Science (~/.claude/claude-science-tools); also
                     # claudeUB / claudeOE
claude -docker       # docker via a colima VM that mounts only this folder
                     # (macOS, see Docker below)
claude -ro ~/ref -rw ../data  # extra RO / RW paths for this launch only
                     # (repeatable; also for sbox), see Per-project paths
claude -netfilter    # network filter on for this launch, asking about unknown
                     # hosts (off by default on macOS); also for sbox
claude -netlearn     # network filter in learn mode (the default on Linux,
                     # NET_FILTER=learn): unknown hosts allowed and appended
                     # to net-allow.conf for review; also for sbox
sbox                 # interactive sandboxed shell
```

## Guide for agents

`GUIDE.md` tells Claude Code (or another coder) inside what the sandbox allows (paths, network,
ssh, GPU, Slurm, docker) and what to ask you for when something is off. Every
session gets it at `$SBOX_GUIDE` (`/run/sbox/GUIDE.md` on Linux), plus, on
Linux, `$SBOX_STATUS` (`/run/sbox/status`): this session's actual settings
(slurm mode, job network, publish ports, GPU, bound paths). Point agents to
it from your global `CLAUDE.md`:

```
## Sandbox (sbox)
If SANDBOX_DIR is set you run inside sbox. Before using Slurm, network, ssh,
GPUs, containers or paths outside the project, or when something is blocked,
read $SBOX_GUIDE and check $SBOX_STATUS for what this session has enabled.
Don't work around the sandbox: ask me for what you need, as the guide says.
```

## Two Claude accounts on one computer

Each account gets its own config dir, selected with `CLAUDE_CONFIG_DIR`:
`~/.claude` (default account) and `~/.claudeUB` (second account). Log in once
in each with `/login`.

1. Give the sandbox RW access to the second dir in `paths.conf`
   (and RO to its `CLAUDE.md`, like the default one; already in
   `paths.conf.example`):

```
CODER_RW_CLAUDE="$(printf '%s\n%s\n' "$HOME/.claude" "$HOME/.claude.json" "$HOME/.claudeUB")"
RO=( ... "$HOME/.claude/CLAUDE.md" "$HOME/.claudeUB/CLAUDE.md" ... )
```

2. Share everything except the login between both accounts:

```
claude-share             # symlinks each entry of ~/.claude into ~/.claudeUB
```

   History, projects, settings, skills, plugins, hooks and `CLAUDE.md` become
   common. Kept per account: `.credentials.json`, `.claude.json` (+ `backups`),
   `policy-limits.json`, `remote-settings.json`. Real files already in
   `~/.claudeUB` are moved to `<name>.pre-share.bak`. Re-run it after Claude
   adds new entries to `~/.claude`.

3. Add the aliases to `~/.bashrc` / `~/.zshrc`. Minimal version, one alias
   per account (the default account needs no variable):

```
alias claude='$HOME/bin/sbox/claude'
alias claudeUB='CLAUDE_CONFIG_DIR=$HOME/.claudeUB $HOME/bin/sbox/claude'
```

4. Optional: run each launch in a tmux session, so it survives a closed
   terminal or ssh disconnect. Needs `tmux`; where it isn't installed and you
   have no admin rights (e.g. a cluster), a conda environment works:
   `conda create -n tmux -c conda-forge tmux`, then add its `bin` to `PATH`.
   These functions replace the aliases above; each opens (or re-attaches to)
   a tmux session running the sandboxed claude with the chosen account:
   `claude`, `claudeUB` and `claudeOE` in this repo's `alias` file (one
   helper, `_claude_tmux`, profile `~/.claude`, `~/.claudeUB`, `~/.claudeOE`).
   Source it from `~/.zshrc` or `~/.bashrc`:

```bash
source "$HOME/bin/sbox/alias"
```

```
# Usage (tmux functions)
claude                 # default account, tmux session named after the folder
claudeUB               # second account, same naming
claude work -c         # session "work", extra args (-c) passed to claude
claudeUB --resume      # args starting with "-" keep the folder name as session
```

   With the tmux functions:
   - The first argument, if it does not start with `-`, is the tmux session
     name, not a prompt. `claude "fix the bug"` names a session; use
     `claude main "fix the bug"` to pass a prompt.
   - Session names don't include the account, by design: one tmux session per
     folder. `tmux new-session -A` attaches if the session exists, so whichever
     account started it keeps running; the other function just re-attaches.
     Give an explicit name to run both accounts side by side.
   - `agy`, `agyUB` and `codex` also start in tmux, in a session named
     `<folder>-agy`, `<folder>-agyUB` / `<folder>-codex`. Their first non-option
     argument is a subcommand (`codex exec ...`, `agy models`, `agyUB login`),
     not a session name, so those (and a bare prompt, `codex "fix the bug"`)
     run directly, without tmux.
   - `codex -c` (or `--continue`) resumes the last codex session of the folder,
     as `claude -c` does: aicode turns it into `codex resume --last`. A `-c`
     followed by `key=value` is still codex's config override.

## Two Antigravity (`agy`) accounts on one computer

Each account gets its own profile dir, selected with `AGY_CONFIG_DIR`:
`~/.gemini` (default `agy`) and `~/.geminiUB` (`agyUB`). `aicode` sets
`AGY_CLI_FORCE_FILE_TOKEN_STORAGE=1` for both profiles so each keeps its own
OAuth token inside `<profile>/antigravity-cli/antigravity-oauth-token-unified-session`
instead of sharing macOS's single global Keychain slot.

1. Give the sandbox RW access to both dirs in `paths.conf` (already in
   `paths.conf.example`):

```
CODER_RW_AGY="$(printf '%s\n' "$HOME/.gemini/" "$HOME/.geminiUB/" "$HOME/.local/bin")"
```

2. Share global config and `settings.json` while keeping credentials, daemon
   locks (`daemon/cli-server.lock`), caches, logs and conversations isolated so
   both accounts can run at once in different terminals:

```
agy-share                # symlinks shared entries from ~/.gemini into ~/.geminiUB
```

3. Log in once per account (stored in each profile's file token store; refreshed
   silently thereafter until expired/revoked):

```
agy-native login         # or `agy login --no-browser`
agyUB-native login       # or `agyUB login --no-browser`
```

   Per-project memory, cache and conversations live under `<project>/.claude/agy`
   and `<project>/.claude/agyUB` (moving with the project folder; `project-state.py`
   updates paths on move), with `agy` / `agyUB` (and `agy-native` / `agyUB-native`)
   defined in `alias`. Only `agy` auto-updates `~/.local/bin/agy` (`agyUB` sets
   `AGY_CLI_DISABLE_AUTO_UPDATE=true` to avoid races).

## VS Code extension

The Claude Code extension normally runs its own bundled binary, unsandboxed.
Point it at `claude-vscode` in VS Code **User** settings (the setting is
machine-scoped, so workspace settings ignore it):

```json
"claudeCode.claudeProcessWrapper": "/Users/<you>/bin/sbox/claude-vscode"
```

Each chat panel then runs the brew `claude` through `aicode`, sandboxed to the
workspace folder plus `paths.conf`. For the second account, also set
`"claudeCode.environmentVariables": [{"name": "CLAUDE_CONFIG_DIR", "value": "/Users/<you>/.claudeUB"}]`.

Notes:
- Linux: `env -i` clears the environment inside bubblewrap, so `lib/linux.sh`
  forwards `CLAUDE_CONFIG_DIR` explicitly. Per-project history isolation
  (`CODER_PROJECT_ISOLATION`) bind-mounts over `~/.claude/projects`,
  `session-env` and `tasks`; after `claude-share` those are symlinks from
  `~/.claudeUB`, so both accounts get the same per-project history.
  `projects` is the exception: sbox replaces that symlink with a real dir and
  binds the project's history onto `~/.claudeUB/projects` directly, since a
  memory path that resolves under `~/.claude` triggers Claude Code's
  sensitive-file prompt.
  To resume that history without sbox, use `claudeUB-native -c` /
  `claudeOE-native -c` (or `claude-native` for `~/.claude`) from `alias`: they link
  `~/.claudeUB/projects/<slug>` to `<project>/.claude/projects/<slug>` and
  run the real claude binary directly (`~/.local/bin`, `/opt/homebrew/bin`
  or `/usr/local/bin`, first found). Remove any older `claudeUB-native` /
  `claudeOE-native` aliases (e.g. in `~/.alias`): zsh expands an alias in
  a function name, so `alias` fails with `parse error near '()'`.

```
paths.conf   define which paths the sandbox gets RO or RW
             CODER_RW_<coder> variables map coder → config dirs (RW)
             (a trailing "/" creates a missing dir, e.g. agy's token store)
             CODER_PROJECT_ISOLATION sets coders with per-project history
             NET_FILTER / NET_ALLOW configure the network filter
             no changes to lib/* needed for new coders
net-allow.conf  "Always allow" answers from the network dialog (local, editable)
```

## Per-project paths

Extra RO/RW paths for one project, without editing `paths.conf`. Either per
launch, `aicode claude -ro PATH -rw PATH` (or `sbox -ro PATH`), or in a
`.paths.local.conf` at the project root:

```
# one per line: ro|rw PATH; ~ and paths relative to the project work
# spaces need no quotes; one pair of surrounding '' or "" is stripped
ro ~/data/reference
rw ../shared-results
```

The project is writable from inside, so the coder could edit this file to
grant itself more next time. It is used only after you approve it: at launch
`aicode`/`sbox` show the real paths it grants and ask y/N, and remember the
answer (a hash of path + content + resolved targets in
`~/.local/state/sbox/approved`, read-only in the sandbox) until the file
changes or one of its paths resolves elsewhere (e.g. a folder swapped for a
symlink). Without a terminal (the VS Code wrapper) an unapproved file
is ignored with a warning. The file is parsed, never sourced.

Paths can't be added to a running session: Seatbelt (macOS) fixes the policy
when the process starts and no sandboxed process can widen it, and bubblewrap
(Linux) builds a mount namespace that can't see host paths. Quit and relaunch
with `-c` to keep the conversation: `claude -c -rw ../data`.
Not visible in `-docker` containers, whose VM mounts only the project.

## Network filter

Default when `NET_FILTER` is unset in paths.conf: `learn` on Linux, `0` (off) on
macOS. `-netfilter` turns it on as `1` for one launch, `-netlearn` as `learn`.
Off, any host is reachable and nothing is logged; on macOS, unix sockets outside
the project (tmux, VS Code) stay blocked, since they lead out of the sandbox.

With `NET_FILTER=learn` or `1`, the sandbox reaches the internet only
through `lib/netproxy.py`, a small HTTP proxy that runs outside the sandbox
and is started by each `aicode`/`sbox` launch (`HTTP(S)_PROXY` point at it).

- Hosts in `NET_ALLOW` (paths.conf) or `net-allow.conf` connect directly.
- `NET_FILTER=1`: any other host opens a dialog: **Deny**, **Allow** (this session) or
  **Always allow** (appended to `net-allow.conf`). No answer in 60 s, or no
  display (SSH session, headless Linux), means deny; the 403 tells the coder
  which file to edit. Both files are read-only inside the sandbox and
  re-read live.
- Linux without a display (ssh, cluster): if the coder was launched inside
  tmux, the question opens as a tmux popup over its screen instead:
  `a` Allow, `A` Always allow, any other key Deny (keys typed in the first
  0.6 s are ignored, so typing meant for the coder can't answer it). Launched
  outside tmux, it is still a 403.
- `NET_FILTER=learn` (Linux default; `-netlearn` forces it for one
  launch, even over `NET_FILTER=0`/`1`): no question, every unknown host is
  allowed and appended to `net-allow.conf` as `host  # learned <date> <project>`.
  `!host` entries still deny. Slurm jobs don't learn: they deny unknown hosts
  as usual.
- Review: while `net-allow.conf` has `# learned` lines, `aicode`/`sbox` list
  them before launching and again after the session ends. `y` confirms them
  (the tag becomes `# confirmed`), `e` opens the file in `$EDITOR` (delete
  lines, or turn them into `!host`), any other key quits before launch, so
  the file can be edited by hand, or after exit leaves them for next time.
  Without a terminal (VS Code wrapper) there is no review.
- Patterns: `host`, `*.host` (subdomains), `host:port` (that port only, e.g.
  `10.10.0.2:22`), `!host` (deny, don't ask).
- HTTPS is tunnelled, not decrypted, so allowing a host allows any traffic
  to it, uploads included.
- Enforcement: on macOS, Seatbelt blocks every outbound connection except
  localhost, unix sockets outside the project, and DNS lookups. On Linux,
  bwrap gets `--unshare-net`, and a forwarder inside the sandbox links
  `127.0.0.1:3128` to the proxy socket. With `-local`, the model server's
  localhost port is bridged the same way (and only that port). With `-slurm-no-sandbox`, Linux keeps the
  host network (slurmctld needs direct TCP), so only tools that honour
  `*_PROXY` are filtered.
- Tools that ignore `*_PROXY` get no network (raw sockets, some node apps).
  `ssh` is the exception: see below.
- Log: `<project>/.tmp/sbox-net.log` (one line per host and session, plus
  every refusal; slurm jobs tagged `(slurm job)`), opened without following
  symlinks since the sandbox can write there. netproxy's own errors stay in
  `~/.local/state/sbox/net.log`.

## ssh (Linux)

The sandbox home is a fresh tmpfs, so there is no `~/.ssh` in it unless
`SSH_DIR` is set in paths.conf. That directory is bound read-only both at its
own path and as `~/.ssh`, so its config, keys and `known_hosts` are what `ssh`
and `git` use — read-only, so the coder can use the key but can't rewrite it
or add host keys.

`~/.ssh/config` inside the sandbox is generated per launch: it `Include`s the
real config first (per-host settings there win) and then adds a global
`ProxyCommand` that tunnels through netproxy (`netproxy.py connect`), since
with `--unshare-net` the proxy is both the only route out and the only
resolver. The target host therefore needs to be in `NET_ALLOW` /
`net-allow.conf` like any other, and it is logged the same way
(`git.iconcologia.net:22`). Without the filter, or with `-slurm-no-sandbox`,
connections are direct and no `ProxyCommand` is added.

`/etc/ssh/ssh_config` is shadowed with an empty file at the same time: bwrap
maps only your own uid, so root-owned files look like `nobody` inside and ssh
would abort with "Bad owner or permissions" before reading anything else.

On macOS no config is generated; ssh to an allowed host goes through the proxy
by hand:
`ssh -o ProxyCommand='nc -X connect -x ${HTTPS_PROXY#http://} %h %p' 10.10.0.2`

- GPU: with `ENABLE_GPU=1` (paths.conf, Linux) the `/dev/nvidia*` devices,
  `/sys/module` (read-only) are bound in when the host has NVIDIA devices,
  so CUDA works inside the sandbox; `CUDA_VISIBLE_DEVICES` is forwarded.
  `ENABLE_GPU=0` hides the GPUs.
- `/dev/shm` (Linux, sessions and jobs): a private tmpfs for POSIX shared
  memory (PostgreSQL, torch dataloaders, NCCL); the host's segments are not
  visible. It uses RAM like `/tmp`.
- Apptainer (Linux, unprivileged/user-namespace install): `/dev/fuse` and a
  private `/var/tmp` are always provided; add `/var/lib/apptainer` (session
  dir) and `/sys` to `RO` in paths.conf. Without `/dev/fuse` each run of a
  `.sif` extracts the whole image into `/tmp`, a tmpfs (RAM) here. `--nv`
  needs `ENABLE_GPU=1`.

## Slurm (Linux)

On by default where `sbatch` is on PATH (`ENABLE_SLURM` unset in paths.conf;
`ENABLE_SLURM=0` turns it off). `claude -sl` (or `ENABLE_SLURM=broker`) gives the sandbox
`sbatch`, `squeue`, `scancel`, ... without giving it munge: the commands are
shims that talk to a broker running outside the sandbox (`lib/slurmproxy.py`).
The broker checks each submission against an allowlist of sbatch options and
submits a launcher that runs the script inside bwrap on the compute node, with
the same paths as the interactive sandbox (project RW, paths.conf binds) but
no agent config, no ssh and no network. Design, limits and tests: SLURM.md.

- Batch jobs and arrays only, single node: no `srun`, `salloc`, MPI or
  interactive jobs. `scancel` only for jobs sbox submitted from this project;
  `scontrol` only `show`.
- `SLURM_MAX_RUNNING` (default 20) caps sbox jobs + array tasks, running or
  pending, across all sessions: arrays get a `%N` throttle to fit, and sbatch
  is refused when it's used up.
- `--signal=B:USR1@120` (or USR2, HUP, TERM) and `scancel -b -s USR1 <job>`
  reach the script, e.g. to checkpoint before the time limit.
- Launcher messages (e.g. a node without usable bwrap: the job fails with exit
  97 without running) go to `~/.local/state/sbox/slurm/logs/<project>-<hash>/`,
  readable from the sandbox; the job's own `-o/-e` go where you asked.
- Paths only some nodes have (`/scratch` on the GPU nodes): list them in
  `NODE_RO`/`NODE_RW`, not `RO`/`RW`, which drop paths missing where you
  launch.
- `sbatch --publish=PORT` (port in `SLURM_PUBLISH_PORTS`) makes a server the
  job runs on its `127.0.0.1:PORT` reachable at `<node>:PORT` from the
  cluster, e.g. a vLLM server for other jobs or the sandbox (allow the node
  in `NET_ALLOW`/`net-allow.conf`; clients go through `HTTP_PROXY`). Anyone
  who can reach the node can connect; an API key is optional (pass it in the
  server's env or a file, not on the command line), see GUIDE.md.
- `module` (Lmod) isn't defined in jobs: source `/etc/profile.d/lmod.sh` in
  the script. conda: `source "$(dirname "$(dirname "$CONDA_EXE")")/etc/profile.d/conda.sh"`.

`claude -slurm-no-sandbox` (`ENABLE_SLURM=1`) is the old direct mode, for what
the broker can't do (MPI, srun, interactive jobs): the sandbox gets munge, so
it can submit anything and its jobs run unsandboxed with your full access,
and the network filter becomes advisory. A warning is printed at every launch.

## Docker (macOS)

`aicode <coder> -docker` (`SBOX_DOCKER=1` for `sbox` or the VS Code wrapper)
gives the sandbox a docker daemon that only sees the project folder.

- A container is root in its VM, so what the VM mounts is the real
  boundary. OrbStack (whole Mac filesystem), your own colima (`~`) and lima
  (`~`) would undo the sandbox: sockets under `~/.orbstack`, `~/.colima` and
  `~/.lima` are denied, also with `NET_FILTER=0` (`/var/run/docker.sock`
  may point into `~/.orbstack`). They keep working outside the sandbox.
- Two VMs: yours (e.g. colima's `default` profile, mounting `~`) and colima
  profile `sbox`, shared by all sandboxed projects. Images can't be shared
  between two VMs, so an image used on both sides is stored twice, not once
  per project. Copy it instead of pulling it again:
  `docker save IMG | DOCKER_HOST=unix://$HOME/.colima/sbox/docker.sock docker load`
- `-docker` starts `sbox`, outside the sandbox, with the project as its only
  mount (rw, same path, virtiofs) and sets `DOCKER_HOST` to its socket.
  virtiofs is pinned because with sshfs a root guest can read any host
  file; it needs vz (macOS 13+), so older Intel Macs fail to start (qemu
  would need 9p). The sandbox gets that socket only, never `~/.colima`, so
  it can't change the mounts; don't add `~/.colima` to `paths.conf`.
  `docker run -v "$PWD:/w"` works; other host paths (`-rw` or `.paths.local.conf`
  dirs too) appear empty in containers.
- One project at a time: `-docker` in another project restarts `sbox` with
  that mount (about 20 s, its running containers stop). While a `-docker`
  session of a different project is still open it starts without docker
  instead, with a message at launch and again at exit. Sessions are
  tracked in `~/.colima/sbox/sessions`.
- The VM keeps running after the session: `colima stop -p sbox`. Size: colima
  defaults (2 CPUs, 2 GB) unless your colima template says otherwise.
- colima 0.10.3 can leave the VM without DNS (`docker pull`: `lookup ... on
  [::1]:53`), [abiosoft/colima#1611](https://github.com/abiosoft/colima/issues/1611):
  its dnsmasq setup is skipped when apt lists dnsmasq as upgradable. Fix it
  on every start, manual or `-docker`, in `~/.colima/sbox/colima.yaml`
  (replacing `provision: []`; also in `~/.colima/_templates/default.yaml` to
  survive `colima delete`). It only acts when lookups fail and then points
  the VM at `192.168.5.2`, the upstream colima's dnsmasq would use anyway:
  ```yaml
  provision:
    - mode: after-boot
      script: |
        getent hosts registry-1.docker.io >/dev/null && exit 0
        sudo rm -f /etc/resolv.conf
        echo nameserver 192.168.5.2 | sudo tee /etc/resolv.conf >/dev/null
  ```
- `~/.docker` stays hidden (credentials): each session gets a temporary
  `DOCKER_CONFIG` linking the CLI plugins (compose, buildx, from
  `~/.docker/cli-plugins` or Homebrew), so a `docker login` inside lasts one
  session.
- The VM has its own network: containers bypass the network filter.
- Linux: `-docker` is ignored.

```
sandbox method:
  linux:  bwrap (bubblewrap)
          (on diskless nodes whose / is the initial ramfs, "rootfs", bwrap
          runs after re-rooting onto a bind mount of /: plain bwrap fails
          there with "pivot_root: Invalid argument")
          bwrap is taken from PATH, else from lib/bin/bwrap (a copy shipped
          with sbox for hosts without the package; x86_64)
  macos:  sandbox-exec; writes are allowlisted everywhere (project, paths.conf
          RW, temp dirs), so /usr/local, /Applications, /Volumes stay
          read-only or hidden; Apple Events are denied (no osascript
          control of Terminal, VS Code, Finder)
```
