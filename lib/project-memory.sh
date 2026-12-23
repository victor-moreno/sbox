# project-memory.sh — each agent's memory and chats live in the project:
# <project>/.claude/memory and .claude/projects/<slug> for claude, .claude/codex
# and .claude/agy (end of this file), .claude/hermes (../hermes).
# Sourced (bash) by ../aicode; ../alias (zsh too) calls it through bash.
#
# By default claude keeps it in ~/.claude/projects/<slug of the path>/memory,
# so renaming or moving a project orphans it. autoMemoryDirectory (a claude
# setting) points it at the project instead, on macOS and Linux alike. History
# has no such setting: Linux bind-mounts it (lib/linux.sh), macOS links it.

# path -> claude's project-folder name. python: [^a-zA-Z0-9] matches accented
# letters differently across shells
_sbox_slug() {
  python3 -c 'import re,sys,unicodedata as u; print(re.sub("[^a-zA-Z0-9]","-",u.normalize("NFC",sys.argv[1])))' "$1"
}

# transcripts and memories must not reach a repo that doesn't ignore .claude
_sbox_private_dir() {
  mkdir -p "$1" && { [ -e "$1/.gitignore" ] || echo '*' > "$1/.gitignore"; }
}

# is a claude session open in this folder? (<config dir>/sessions/<pid>.json)
_sbox_claude_live() {
  python3 - "$1" "$2" <<'PY'
import glob, json, os, sys
for f in glob.glob(sys.argv[1] + "/sessions/*.json"):
    try:
        d = json.load(open(f))
        if d.get("cwd") == sys.argv[2]:
            os.kill(int(d["pid"]), 0)
            sys.exit(0)
    except (OSError, ValueError, KeyError):
        pass
sys.exit(1)
PY
}

# project dir: keep its chat history in the project. Run before claude starts.
sbox_project_history() {
  local proj="$1" hist="$1/.claude/projects" cfg="${CLAUDE_CONFIG_DIR:-$HOME/.claude}" slug old="" d f central
  [ "$proj" != "$HOME" ] && mkdir -p "$proj/.claude" 2>/dev/null && [ -w "$proj/.claude" ] || return 0
  slug="$(_sbox_slug "$proj")"
  # claude shortens longer names with a hash of its own: leave those alone
  [ ${#slug} -le 200 ] || return 0
  _sbox_private_dir "$hist"
  central="$cfg/projects/$slug"
  if [ ! -e "$hist/$slug" ]; then
    # moved project: its history is under the old path's slug, the shortest one
    # (worktrees and subfolders have longer names)
    for d in "$hist"/*/; do
      d="${d%/}"
      [ -d "$d" ] || continue
      if [ -z "$old" ] || [ ${#d} -lt ${#old} ]; then old="$d"; fi
    done
    if [ -n "$old" ]; then
      mv "$old" "$hist/$slug"
      # the link left at the old path now points nowhere
      d="$cfg/projects/${old##*/}"
      [ -L "$d" ] && [ ! -e "$d" ] && rm "$d"
    fi
  fi
  [ "$(uname -s)" = Darwin ] || return 0
  if [ -d "$central" ] && [ ! -L "$central" ]; then
    # still in ~/.claude: move it here, unless a session is writing to it
    if _sbox_claude_live "$cfg" "$proj"; then
      echo "sbox: claude is open in this folder, history moves here at a later launch" >&2
      return 0
    fi
    mkdir -p "$hist/$slug"
    for f in "$central"/* "$central"/.[!.]*; do
      [ -e "$f" ] && [ ! -e "$hist/$slug/${f##*/}" ] && mv "$f" "$hist/$slug/"
    done
    # what exists in both places is kept aside, never overwritten
    rmdir "$central" 2>/dev/null || mv "$central" "$central.pre-project.bak" || return 0
  fi
  mkdir -p "$hist/$slug" "$cfg/projects"
  ln -sfn "$hist/$slug" "$central"
}

# project dir -> prints its memory dir, created and seeded on first use.
# Prints nothing for $HOME (~/.claude is claude's own config dir) or a
# read-only folder: claude then falls back to its default.
sbox_project_memory() {
  local proj="$1" mem="$1/.claude/memory" root slug src
  [ "$proj" != "$HOME" ] && mkdir -p "$proj/.claude" 2>/dev/null && [ -w "$proj/.claude" ] || return 0
  if [ ! -e "$mem" ]; then
    # copy what claude had for this project, which it keys by git root. Not
    # moved: ~/.claude may be synced to another machine. The other places are
    # Linux's per-project history (lib/linux.sh), under this path's slug or,
    # if the project was moved since, an older one.
    root="$(git -C "$proj" rev-parse --show-toplevel 2>/dev/null)" || root="$proj"
    slug="$(_sbox_slug "$root")"
    for src in "${CLAUDE_CONFIG_DIR:-$HOME/.claude}/projects/$slug/memory" \
        "$proj/.claude/projects/$slug/memory" "$proj"/.claude/projects/*/memory; do
      [ -f "$src/MEMORY.md" ] || continue
      # via a temp name: an interrupted copy must not pass for a finished one
      rm -rf "$mem.tmp"
      cp -Rp "$src" "$mem.tmp" && mv "$mem.tmp" "$mem"
      echo "sbox: project memory copied from $src to $mem" >&2
      break
    done
    _sbox_private_dir "$mem"
  fi
  printf '%s' "$mem"
}

# memory dir (may be empty), "sandbox-off" or nothing -> --settings JSON
sbox_claude_settings() {
  python3 -c 'import json,sys
d={}
if sys.argv[2]=="sandbox-off": d["sandbox"]={"enabled":False}
if sys.argv[1]: d["autoMemoryDirectory"]=sys.argv[1]
print(json.dumps(d))' "$1" "${2:-}"
}

# codex and agy keep all state in one dir, so each project gets its own, with
# login, settings and plugins linked from the shared one.
# coder, shared dir, entries to link -> prints the project's state dir, or
# nothing if the project can't hold one (the coder then uses the shared dir)
_sbox_project_home() {
  local coder="$1" real="$2" proj="${SANDBOX_DIR:-$(pwd -P)}" home n; shift 2
  home="$proj/.claude/$coder"
  [ "$proj" != "$HOME" ] && [ -d "$real" ] && mkdir -p "$proj/.claude" 2>/dev/null && [ -w "$proj/.claude" ] || return 0
  _sbox_private_dir "$home"
  for n in "$@"; do
    mkdir -p "$(dirname "$home/$n")"
    if [ -f "$home/$n" ] && [ ! -L "$home/$n" ]; then
      # the tool replaced the link by a file (atomic save): a newer login or
      # setting goes back to the shared dir, or the others would keep a stale one
      [ "$home/$n" -nt "$real/$n" ] && cp -p "$home/$n" "$real/$n"
      rm "$home/$n"
    fi
    if [ -e "$real/$n" ] && { [ -L "$home/$n" ] || [ ! -e "$home/$n" ]; }; then
      ln -sfn "$real/$n" "$home/$n"
    fi
  done
  if ! python3 "$SBOX_ROOT/lib/project-state.py" "$coder" "$home" "$real" "$proj" >&2; then
    echo "sbox: could not update the $coder chats in $home" >&2
  fi
  printf '%s' "$home"
}

sbox_codex_home() {
  _sbox_project_home codex "$HOME/.codex" auth.json auth.json.lock auth.lock config.toml \
    AGENTS.md skills plugins prompts rules packages installation_id version.json models_cache.json
}

sbox_agy_home() {
  local d=antigravity-cli
  _sbox_project_home agy "$HOME/.gemini" config GEMINI.md $d/settings.json $d/installation_id \
    $d/jetski_state.pbtxt $d/telemetry_force_disabled $d/builtin $d/bin $d/updater $d/cache/onboarding.json
}
