#!/bin/sh
# Turns on git-secrets in this clone. Its hooks then refuse a commit, a commit message or a push that holds a secret:
# a private key, an access token or an API key (Tools/Secrets/patterns.txt, and AWS's own patterns).
#
#   brew install git-secrets
#   Tools/Secrets/install.sh [your-private-patterns-file]
#
# your-private-patterns-file: patterns of your own that must not be published either, such as your machines' names
# and addresses and your home folder, one extended regular expression per line (no spaces; # starts a comment).
# Keep it outside the repository. It is read on every check, as patterns.txt is, so edits take effect at once; run
# this again only if the file moves.
#
# Exceptions that only look like secrets (a test's fake token) go in .gitallowed at the repository's root.
# Check every file now: git secrets --scan. Commits: Tools/Secrets/scan-commits.sh <revisions>.
# Running this again is safe, and brings the hooks up to date with Tools/Secrets.
set -eu

command -v git-secrets >/dev/null 2>&1 || {
    echo "git-secrets isn't installed. On a Mac: brew install git-secrets" >&2
    exit 1
}
root=$(git rev-parse --show-toplevel)
# Hooks belong to the repository, not one worktree, so every worktree gets them.
hooks=$(cd "$(git rev-parse --git-common-dir)" && pwd)/hooks
case "$root" in
    *" "*) echo "git-secrets runs its pattern files by path, and this clone's path has a space in it: $root" >&2; exit 1 ;;
esac
mkdir -p "$hooks"

# Exits non-zero when AWS's patterns are already registered.
git secrets --register-aws >/dev/null 2>&1 || true

# Providers are commands git-secrets runs on every check. This clone's own ones are replaced, AWS's is kept.
git config --unset-all secrets.providers '^grep -Ehv ' 2>/dev/null || true
git config --add secrets.providers "grep -Ehv ^(#|\$) $root/Tools/Secrets/patterns.txt"
if [ $# -gt 0 ]; then
    private=$(cd "$(dirname "$1")" && pwd)/$(basename "$1")
    [ -f "$private" ] || { echo "No such file: $1" >&2; exit 1; }
    case "$private" in
        "$root"/*) echo "Keep your private patterns outside the repository: $private would be published." >&2; exit 1 ;;
        *" "*) echo "git-secrets can't read a pattern file whose path has a space: $private" >&2; exit 1 ;;
    esac
    git config --add secrets.providers "grep -Ehv ^(#|\$) $private"
fi

# The hooks are copies, so they keep working whatever is checked out (an old branch has no Tools/Secrets).
cp "$root/Tools/Secrets/hook" "$hooks/glass-secrets"
cp "$root/Tools/Secrets/scan-commits.sh" "$hooks/glass-secrets-scan-commits"
chmod +x "$hooks/glass-secrets" "$hooks/glass-secrets-scan-commits"
for name in pre-commit commit-msg prepare-commit-msg pre-push; do
    hook="$hooks/$name"
    ours=$(printf '#!/bin/sh\nexec "$(dirname "$0")/glass-secrets" %s "$@"' "$name")
    # Written only where there is none yet, or git-secrets' own two lines (`git secrets --install`), or this one.
    if [ ! -e "$hook" ] || [ "$(cat "$hook")" = "$ours" ] ||
        { [ "$(wc -l < "$hook")" -le 2 ] && grep -q "^git secrets --" "$hook"; }; then
        printf '%s\n' "$ours" > "$hook"
        chmod +x "$hook"
    elif grep -q "glass-secrets\" $name" "$hook"; then
        :   # a hook of your own that already runs this check
    else
        echo "Your own $name hook is left as it is ($hook): have it run" >&2
        echo "  \"\$(dirname \"\$0\")/glass-secrets\" $name \"\$@\"  (for pre-push, with the hook's input on its input)." >&2
    fi
done

echo "git-secrets is on in this clone. Patterns: AWS's, and each file a provider reads:"
git config --get-all secrets.providers | sed -n 's/^grep -Ehv [^ ]* /  /p'
