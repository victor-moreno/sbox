# net-review.sh — sourced by aicode and sbox (bash).
# In learn mode (NET_FILTER=learn, the Linux default, or -netlearn) netproxy appends
# unknown hosts to net-allow.conf as "host  # learned <date> <project>". They
# are shown before each launch and after each exit until the user confirms
# them, which turns the tag into "# confirmed". Only with a terminal.
# $1: launch (anything but y/e quits, so the file can be edited by hand)
#     exit   (anything but y/e leaves them for the next launch)
sbox_net_review() {
  local f="$SBOX_ROOT/net-allow.conf" n k out
  [ -t 0 ] && [ -t 2 ] && [ -f "$f" ] || return 0
  while grep -q '# learned ' "$f"; do
    # lines appended after this point (another session) stay unconfirmed
    n=$(wc -l < "$f")
    echo "" >&2
    echo "sbox: hosts allowed in learn mode, not reviewed yet ($f):" >&2
    grep '# learned ' "$f" | sed 's/^/  /' >&2
    if [ "$1" = launch ]; then
      printf 'sbox: [y] confirm  [e] edit now  [other] quit to edit by hand: ' >&2
    else
      printf 'sbox: [y] confirm  [e] edit now  [other] ask again next launch: ' >&2
    fi
    read -r k || k=
    case "$k" in
      y|Y)
        # rewrite in place (keeps the inode, a symlink stays a symlink), under
        # the lock netproxy appends with: a host another session learns
        # meanwhile was lost between read and rewrite
        python3 -c '
import fcntl, sys
n = int(sys.argv[2])
with open(sys.argv[1], "r+") as f:
    fcntl.flock(f, fcntl.LOCK_EX)
    lines = f.readlines()
    lines[:n] = [l.replace("# learned ", "# confirmed ", 1) for l in lines[:n]]
    f.seek(0)
    f.writelines(lines)
    f.truncate()
' "$f" "$n"
        return 0 ;;
      e|E) "${EDITOR:-vi}" "$f" ;;
      *)
        [ "$1" = launch ] && { echo "sbox: edit $f, then relaunch" >&2; exit 1; }
        return 0 ;;
    esac
  done
}
