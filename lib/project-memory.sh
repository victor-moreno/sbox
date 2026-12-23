# project-memory.sh — claude's memory and chat history live in the project:
# <project>/.claude/memory and <project>/.claude/projects/<slug>.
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
