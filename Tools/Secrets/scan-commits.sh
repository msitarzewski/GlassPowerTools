#!/bin/sh
# Checks commits with git-secrets: the lines they add, each named by its file and line as a commit's check names
# it (so .gitallowed applies the same way), and their messages. Lines a commit removes are not checked.
#
#   Tools/Secrets/scan-commits.sh <git log revisions...>
#   Tools/Secrets/scan-commits.sh origin/main..HEAD          what a push of HEAD to main would send
#   Tools/Secrets/scan-commits.sh origin/main                everything main has published
#
# Exits 1, listing the lines, when one matches a pattern .gitallowed doesn't allow. Tools/Secrets/pre-push uses it.
set -eu

root=$(git rev-parse --show-toplevel)
work=$(mktemp -d "${TMPDIR:-/tmp}/scan-commits.XXXXXX")
trap 'rm -rf "$work"' EXIT

# Byte by byte (LC_ALL=C): a patch can hold bytes that aren't text in any encoding, and macOS's awk stops at them.
git -C "$root" log --patch --unified=0 --no-color --no-ext-diff --no-renames --format='commit-message %H%n%B' "$@" |
LC_ALL=C awk '
    /^commit-message [0-9a-f]+$/ { mode = "message"; sha = substr($2, 1, 12); n = 0; next }
    mode == "message" && /^diff --git / { mode = "diff" }
    mode == "message" { n++; print "commit " sha " message:" n ":" $0; next }
    /^diff --git / { path = ""; next }
    /^\+\+\+ / { path = substr($0, 5); sub(/^b\//, "", path); next }
    /^@@ / { match($0, /\+[0-9]+/); line = substr($0, RSTART + 1, RLENGTH - 1) + 0; next }
    /^\+/ { print path ":" line ":" substr($0, 2); line++; next }
' > "$work/lines"

# Run in the repository, so its patterns and .gitallowed apply; name lines by their file, not this scratch copy.
cd "$root"
if git secrets --scan "$work/lines" 2> "$work/found"; then
    exit 0
fi
sed "s#^$work/lines:[0-9]*:##" "$work/found" >&2
exit 1
