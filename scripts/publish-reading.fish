#!/usr/bin/env fish
# Publish daily readings to thecatechumensjournal.com.
#
# Usage:  publish-reading              publish every new or changed reading
#         publish-reading --dry-run    show what would be published, change nothing
#
# Theoria saves its exports into this repo's readings/ folder. This script
# commits the new ones and pushes them; GitHub then rebuilds the site.
# It never commits anything outside readings/.

argparse n/dry-run h/help -- $argv; or exit 2
if set -q _flag_help
    echo "Usage: publish-reading [--dry-run]"
    exit 0
end

function fail
    echo "✗ $argv" >&2
    exit 1
end

# Find the blog from this file's own location (realpath follows the link in
# ~/.local/bin), so the command works from any folder.
set repo (path dirname (path dirname (path resolve (status filename))))
cd $repo; or fail "Can't open $repo"

# Only main goes live, so refuse to publish from another branch.
set branch (git branch --show-current)
test "$branch" = main; or fail "The blog is on branch '$branch'. Run: git -C $repo switch main"

# --- 1. Find new or changed readings ---------------------------------------
# First command: files git knows about that changed. Second: brand-new files.
set readings
for file in (begin
        git diff --name-only HEAD -- readings
        git ls-files --others --exclude-standard -- readings
    end | sort -u)
    string match -qr '^readings/Orthodox_Daily_Reading_\d{4}-\d{2}-\d{2}\.html$' -- $file; or continue
    test -f $file; or continue # deleted: leave that for you to commit yourself

    # The site build needs these two pieces. Checking here catches a
    # half-written or changed export before it goes anywhere.
    if not grep -q '<main>' $file; or not grep -q '</main>' $file; or not grep -q '<div class="meta">' $file
        fail "$file doesn't look like a complete Theoria export. Export it again."
    end
    set -a readings $file
end

# --- 2. Commit them ---------------------------------------------------------
if test (count $readings) -gt 0
    set dates (string match -rg '(\d{4}-\d{2}-\d{2})' -- $readings)
    echo "Readings to publish: "(string join ', ' $dates)
    if set -q _flag_dry_run
        echo "Dry run: nothing changed."
        exit 0
    end
    git add -- $readings; or fail "git add failed."
    # Naming the files here keeps anything else you have staged out of the commit.
    git commit --quiet -m "Add daily reading "(string join ', ' $dates) -- $readings
    or fail "git commit failed."
end

# --- 3. Get in step with GitHub, then push ----------------------------------
git fetch --quiet origin main; or fail "Couldn't reach GitHub. Your reading is saved; run this again when you're online."

if test (git rev-list --count origin/main..HEAD) -eq 0
    # Nothing new, and nothing left over from an earlier failed push.
    echo "Nothing new to publish."
    set exports ~/Documents/Theoria_Exports
    if test -d $exports; and test (path resolve $exports) != $repo/readings
        echo "Note: $exports isn't linked to $repo/readings, so new exports won't show up here."
    end
    exit 0
end

if set -q _flag_dry_run
    echo "Commits waiting to be pushed:"
    git --no-pager log --oneline origin/main..HEAD
    exit 0
end

# Put your commits on top of anything new on GitHub. --autostash sets aside
# unfinished edits elsewhere in the blog and puts them back afterwards.
if not git rebase --quiet --autostash origin/main
    git rebase --abort 2>/dev/null
    fail "Your copy and GitHub both changed the same thing. Nothing was pushed; run 'git status' in $repo."
end

git push --quiet origin main; or fail "Push failed. Your reading is saved; run this again to retry."

echo "✓ Published. Live in a minute or two: https://thecatechumensjournal.com/daily-reading/"
