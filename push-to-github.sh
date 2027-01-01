#!/bin/bash
# Company Compass: clears leftover git locks, then uploads your commits to GitHub using YOUR login.
# It never deletes, overwrites or force-pushes anything.
DIR="${1:-$HOME/Documents/Company Compass App}"
ERR="$(mktemp)"
say(){ printf '\n%s\n' "$1"; }
cd "$DIR" 2>/dev/null || { say "STOP: can't find the folder: $DIR"; exit 1; }
git rev-parse --git-dir >/dev/null 2>&1 || { say "STOP: this folder isn't a git project: $DIR"; exit 1; }
GD="$(cd "$(git rev-parse --git-dir)" && pwd)"

# 1. Leftover lock files (a common reason git refuses to work). Moved aside, not deleted.
LOCKS="$(find "$GD" -name '*.lock' -type f -not -path "$GD/old-locks/*")"
RECENT="$(find "$GD" -name '*.lock' -type f -mmin -2 -not -path "$GD/old-locks/*")"
if [ -n "$RECENT" ]; then
  say "STOP: git was busy in the last 2 minutes (in Terminal, GitHub Desktop or Claude). Close it, wait 2 minutes and run this again."; exit 1
fi
n=0
while IFS= read -r f; do
  [ -n "$f" ] || continue
  mkdir -p "$GD/old-locks" && mv "$f" "$GD/old-locks/$(basename "$f").$(date +%s).$n" && n=$((n+1))
done <<< "$LOCKS"
[ "$n" -gt 0 ] && say "Cleared $n leftover lock file(s)."

# 2. Where things stand.
B="$(git symbolic-ref --short HEAD 2>/dev/null)" || { say "STOP: the project isn't on a branch. Send Claude this message."; git status | head -5; exit 1; }
git remote get-url origin >/dev/null 2>&1 || { say "STOP: no GitHub address is set for this project. Send Claude this message."; exit 1; }
say "Branch: $B. Latest commit on this Mac:"; git log -1 --format='  %h  %s  (%cd)' --date=short

# 3. Check GitHub first, so nothing there gets overwritten.
say "Contacting GitHub..."
if ! git fetch origin 2>"$ERR"; then
  cat "$ERR"
  say "STOP: GitHub didn't accept the connection. If it mentions a password, username or authentication, your saved login has expired."
  echo "Easiest fix: open GitHub Desktop, sign in, choose File > Add Local Repository, pick this folder, then press Push origin."
  exit 1
fi
if git rev-parse -q --verify "origin/$B" >/dev/null; then
  ahead=$(git rev-list --count "origin/$B..HEAD"); behind=$(git rev-list --count "HEAD..origin/$B")
  if [ "$behind" -gt 0 ]; then
    say "STOP: GitHub has $behind commit(s) that this Mac doesn't (this Mac has $ahead new). Nothing was changed."
    git log --format='  on GitHub: %h  %s  (%an, %cd)' --date=short "HEAD..origin/$B" | head -10
    echo "Send Claude this message so the two can be combined safely."; exit 1
  fi
  [ "$ahead" -eq 0 ] && { say "GitHub already has everything from this Mac. Nothing to upload."; exit 0; }
  say "Uploading $ahead commit(s)..."
fi

# 4. Upload.
if git push -u origin "$B" 2>"$ERR"; then
  say "DONE: GitHub is up to date. Vercel normally updates the website within a minute or two."
else
  cat "$ERR"; say "STOP: the upload was refused. Copy everything above and send it to Claude."; exit 1
fi
