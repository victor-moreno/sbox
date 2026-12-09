#!/usr/bin/env bash
# Runs `claude` UNSANDBOXED against a local server that exposes the Anthropic
# Messages API at /v1/messages (vLLM >= 0.26). The sandboxed equivalent is
# `claude -local`, which is what you normally want; this script exists to test
# the same setup with sbox out of the picture.
#
# Only affects this process/terminal - other terminals running plain `claude`
# keep using your normal Anthropic login.
set -euo pipefail

# same setup as claude -local (model id and context window read from the
# server, LOCAL_LLM_MODEL_ID honoured); one copy, the two had drifted
source "$(cd "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)/../lib/local-llm.sh"

# the real binary, not a PATH lookup: on PATH, claude may be the sbox shim
for _c in /opt/homebrew/bin/claude "$HOME/.local/bin/claude" /usr/local/bin/claude; do
  [ -x "$_c" ] && exec "$_c" "$@"
done
echo "claude binary not found" >&2; exit 1
