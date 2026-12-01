# git-secrets on every commit, message and push (2026-11-30)

**Objective.** The owner, 2026-11-30: "make sure we use gitsecrets". Decision D117, rule 68.
**Owner:** this session. **Authorization:** his ask; local changes; committed and pushed at his word 2026-12-01.

## Reuse
- Nothing in the repository scanned commits: rule 61 relied on review, and the 2026-10-18 scan before the first push
  was a one-off script, not kept. `.git/hooks/pre-push` (local, untracked) refused only history from before that
  day's rewrite; it now also runs the push check below.
- git-secrets 1.3.0 (awslabs, Apache-2.0, Homebrew `git-secrets`): a development tool, not linked into the app, so no
  acknowledgement entry. Its own behaviours that shaped this: patterns are split on whitespace (write
  `[[:space:]]`); a provider is a command run without a shell (`grep -Ehv ^(#|$) <file>` reads a pattern file and
  skips comments and blank lines, since an empty pattern would match everything); `.gitallowed` at the root is read
  for allowed patterns, matched against the whole finding line (`file:line:text`).

## Built
- `Tools/Secrets/install.sh [private-patterns-file]`: registers AWS's patterns, adds `patterns.txt` and, if given, a
  private file outside the repository as providers (re-run safe: its own providers are replaced, AWS's kept), and
  copies `Tools/Secrets/hook` and `scan-commits.sh` into the repository's common hooks folder (every worktree shares
  it; copies, so the hooks work whatever is checked out, an old branch without `Tools/Secrets` included). It writes
  `pre-commit`, `commit-msg`, `prepare-commit-msg` and `pre-push` as one line each that runs the copy, where there is no
  hook yet, or git-secrets' own, or its own; a hook of the clone's own is left, with the line to add to it.
- `Tools/Secrets/hook` (installed as `glass-secrets`): git-secrets' checks for the three commit hooks, and for a push
  `scan-commits.sh` over each ref's new commits. It refuses, never skips, when it can't check: git-secrets not found
  (Homebrew's folders are put on PATH first, since a commit or push from an app has a short one), or a provider's
  pattern file gone (git-secrets itself would carry on with fewer patterns).
- `Tools/Secrets/patterns.txt`: private keys (PEM, OpenSSH, PGP), GitHub, GitLab, npm and Hugging Face tokens,
  Anthropic, OpenAI and Google keys, Slack, Stripe and Tailscale keys, signed JWTs, Apple app-specific passwords.
- `Tools/Secrets/scan-commits.sh <revisions>`: the lines the commits add, each named `file:line:` as a commit's scan
  names it, and each message as `commit <id> message:<n>:`, scanned in the repository so its patterns and
  `.gitallowed` apply. Byte by byte (`LC_ALL=C`): macOS's awk stopped at a patch byte that isn't UTF-8.
- `.gitallowed`: a test's token of x's (`TypeAheadHistoryTests`); a private key's first line closed at once by its
  quote or backtick (after a `\n` at most: the SSH code that reads keys; the help), in a `//` comment, and starting a
  line or its string in a `Tests/` file (throwaway keys, here and in the vendored packages' tests). Each with its
  reason. An allowed pattern passes its whole line, so each is as narrow as the text it is for.
- Docs: `CONTRIBUTING.md` (turn it on once per clone), `README.md` (Contributing), `AGENTS.md` (Secrets),
  `projectRules.md` rule 68.

## A private side, per clone
Patterns that name the owner's machines, addresses and folders can't be in the repository (they would publish what
they guard), so each clone's owner keeps a file of them outside it and passes it to `install.sh`. This clone's is
made from live sources, not a hand list (rule 61's lesson); where it is and what it holds is recorded outside the
repository. Ordinary words that are also machines' names can't be patterns (they would refuse everyday text), so
rule 61's review still matters.

## Checks
- **Each pattern bites:** a made-up sample for every public pattern (16, AWS's included) and every private one,
  each in a file of its own, scanned with this clone's configuration: all refused. Allowed text (the x token, a key
  header in code and in the help, AWS's documented example key) passes.
- **The hooks:** in a scratch repository given this clone's configuration (no commit made; the hooks run directly):
  `--pre_commit_hook` refuses a staged file holding a key and passes a clean one; `--commit_msg_hook` refuses a
  message holding a token.
- **The push check:** fed a ref by hand, as git feeds it: refused a local branch whose old history names private
  machines; passed main's last 20 commits.
- **Today's tree:** `git secrets --scan` (tracked) and `--untracked`: clean.
- **Main's whole published history:** `Tools/Secrets/scan-commits.sh origin/main`, every added line and message
  (about 4.5 minutes): clean. A first pass piped `git log -p` into `git secrets --scan -`, where a line carries no file
  name, so `.gitallowed` couldn't recognise test keys and code; that is why the script names each line by its file.

## An independent check, and what it changed
An agent given only the repository and the question (not this note) found, each confirmed with a sample:
- The first quote allowance (`["\`]-----BEGIN…`) passed a real key in a JSON string (`"private_key": "-----BEGIN
  PRIVATE KEY-----\nMII…"`) and a whole key on one Swift line. Now the header must be closed at once.
- A local allowance, for a private name that is also a common tool's (the tool is named in the code), passed the name
  in any string. Now it names only the three lines that mean the tool.
- The push check skipped silently without git-secrets on PATH (a push from an app); a moved pattern file went
  unnoticed; re-running the installer misread its own push hook. Now the hooks refuse, and the installer recognises
  its hooks by content.
Proven after the change: the JSON key, the one-line key, a quoted key outside `Tests/`, that name as a host in a
string and in an ssh command refused; the tree's own key lines pass; a commit refused when a pattern file is gone; with only
`/usr/bin:/bin` on PATH, the push check refuses the old branch and his pre-push passes main's last 20 commits; a copy
of the hook without Homebrew's PATH says git-secrets isn't installed and refuses. Every earlier bite check passes again.

## State
DOCS done. This clone's hooks are on. Committed and pushed 2026-12-01. Other clones: `brew install git-secrets`, then
`Tools/Secrets/install.sh`.
