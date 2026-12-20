#!/bin/sh
# Commit of the last successful deploy, kept on the server in $DEST_DIR/.deployed-commit.
# The deploy compares HEAD with it (not with the previous push), so the files of a push whose
# deploy failed are deployed by the next one.
#
# Usage:
#   deployed-commit.sh read   prints it and sets "base" in $GITHUB_OUTPUT. Without the file
#                             (first deploy), falls back to FALLBACK (the previous push).
#   deployed-commit.sh write  records HEAD_SHA; run as the last step, only after success.
# Input (env): DEST_DIR, SSH_* (see ssh.sh), HEAD_SHA (write), FALLBACK (read)
set -e

. "$(dirname "$0")/ssh.sh"

STATE="$DEST_DIR/.deployed-commit"

case "$1" in
  read)
    base=$(remote "cat '$STATE' 2>/dev/null || true" | tr -d '[:space:]')
    if ! printf '%s' "$base" | grep -Eq '^[0-9a-f]{40}$'; then
      echo "No last deployed commit on the server - comparing with the previous push"
      base="$FALLBACK"
    else
      echo "Last deployed commit: $base"
    fi
    if [ -n "$GITHUB_OUTPUT" ]; then echo "base=$base" >> "$GITHUB_OUTPUT"; fi
    ;;
  write)
    : "${HEAD_SHA:?HEAD_SHA is not set}"
    if ! printf '%s' "$HEAD_SHA" | grep -Eq '^[0-9a-f]{40}$'; then
      echo "Invalid HEAD_SHA: $HEAD_SHA" >&2
      exit 1
    fi
    remote "printf '%s\n' '$HEAD_SHA' > '$STATE.tmp' && mv '$STATE.tmp' '$STATE'"
    echo "Recorded deployed commit: $HEAD_SHA"
    ;;
  *)
    echo "usage: $0 read|write" >&2
    exit 2
    ;;
esac
