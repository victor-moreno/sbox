# extra-paths.sh — per-project / per-launch RO and RW paths on top of
# paths.conf. Sourced (bash) by ../aicode and ../sbox before they dispatch.
#
# Sources, both added to paths.conf's RO/RW by lib/macos.sh and lib/linux.sh
# through SBOX_RO / SBOX_RW (newline-separated):
#   -ro PATH / -rw PATH on the command line (parsed by the caller)
#   .paths.local.conf in the project, one "ro PATH" or "rw PATH" per line
#     (~ and paths relative to the project are expanded, # starts a comment line)
#
# The project is writable from inside the sandbox, so a coder could edit
# .paths.local.conf to grant itself more on the next launch. The file is only
# used after you approve its content at launch (y/N on the terminal); the
# approval is a hash of project path + content + resolved targets in
# SBOX_APPROVED, which the platform scripts keep read-only inside the sandbox.
# Any edit, or a path that now resolves elsewhere (symlink swap), asks again.
# Parsed, never sourced: approving it grants paths, it can't run code.

SBOX_APPROVED="$HOME/.local/state/sbox/approved"
export SBOX_APPROVED
mkdir -p "$SBOX_APPROVED"

# path -> its real path (fails if missing), since Seatbelt matches resolved
# paths and "../data" would never match anything
_sbox_resolve() {
  local p="$1"
  [[ "$p" == "~" || "$p" == "~/"* ]] && p="$HOME${p:1}"
  [[ "$p" == /* ]] || p="$(pwd -P)/$p"
  [[ -e "$p" ]] || return 1
  python3 -c 'import os,sys; print(os.path.realpath(sys.argv[1]))' "$p"
}

# path -> absolute, links kept (the name the user knows it by)
_sbox_abs() {
  local p="$1"
  [[ "$p" == "~" || "$p" == "~/"* ]] && p="$HOME${p:1}"
  [[ "$p" == /* ]] || p="$(pwd -P)/$p"
  printf '%s' "$p"
}

# mode (ro|rw), path
_sbox_add_path() {
  local p
  if ! p="$(_sbox_resolve "$2")"; then
    echo "sbox: $1 $2: no such path, skipped" >&2
    return 0
  fi
  # the name as given, for lib/linux.sh to recreate its links
  SBOX_LINKS+="$(_sbox_abs "$2")"$'\n'
  if [[ "$1" == ro ]]; then
    SBOX_RO+="$p"$'\n'
  else
    SBOX_RW+="$p"$'\n'
  fi
}

# args: mode path pairs from the command line (-ro/-rw without the dash)
sbox_extra_paths() {
  SBOX_RO="" SBOX_RW="" SBOX_LINKS=""
  while [ $# -ge 2 ]; do _sbox_add_path "$1" "$2"; shift 2; done

  # physical path, as the sandbox's SANDBOX_DIR: approvals don't depend on
  # which symlinked path the project was opened through
  local dir conf content granted links hash ans mode path p
  dir="$(pwd -P)"
  conf="$dir/.paths.local.conf"
  if [[ -f "$conf" ]]; then
    # read once: what gets hashed is exactly what gets parsed
    content="$(cat "$conf")"
    # resolve before hashing: the approval covers where the paths point now,
    # so an approved "rw ./data" swapped for a symlink to ~/.ssh from inside
    # the (writable) project asks again instead of granting ~/.ssh silently
    granted="" links=""
    while read -r mode path; do
      # parsed, not sourced: drop one pair of surrounding quotes a user may
      # add out of shell habit, or '/abs' would be taken as relative
      if [[ "$path" == \'*\' || "$path" == \"*\" ]]; then
        path="${path:1:${#path}-2}"
      fi
      case "$mode" in
        ''|'#'*) ;;
        ro|rw)
          if p="$(_sbox_resolve "$path")"; then
            granted+="$mode $p"$'\n'
            links+="$(_sbox_abs "$path")"$'\n'
          else
            echo "sbox: $mode $path: no such path, skipped" >&2
          fi ;;
        *) echo "sbox: $conf: ignored line '$mode $path' (use: ro PATH / rw PATH)" >&2 ;;
      esac
    done <<< "$content"
    hash="$(printf '%s\n%s\n%s' "$dir" "$content" "$granted" | python3 -c 'import hashlib,sys; print(hashlib.sha256(sys.stdin.buffer.read()).hexdigest())')"
    if [[ ! -f "$SBOX_APPROVED/$hash" ]]; then
      if [[ -t 0 && -t 2 ]]; then
        # the resolved targets, not the file text: a symlink shows where it leads
        echo "sbox: $conf is new or changed, it grants:" >&2
        printf '%s' "$granted" | sed 's/^/    /' >&2
        read -r -p "sbox: grant these paths (asked again if the file or a target changes)? [y/N] " ans
        if [[ "$ans" == [yY]* ]]; then
          : > "$SBOX_APPROVED/$hash"
        else
          granted="" links=""
        fi
      else
        echo "sbox: ignoring $conf: new or changed, launch from a terminal to approve it" >&2
        granted="" links=""
      fi
    fi
    while read -r mode p; do
      case "$mode" in
        ro) SBOX_RO+="$p"$'\n' ;;
        rw) SBOX_RW+="$p"$'\n' ;;
      esac
    done <<< "$granted"
    SBOX_LINKS+="$links"
  fi
  export SBOX_RO SBOX_RW SBOX_LINKS
}
