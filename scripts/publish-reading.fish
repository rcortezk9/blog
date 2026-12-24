#!/usr/bin/env fish
# Publish daily readings to thecatechumensjournal.com.
#
# Usage:  publish-reading              publish every new or changed reading
#         publish-reading --dry-run    show what would be published, change nothing
#
# Theoria saves its exports into this repo's readings/ folder. This script
# commits the new ones and pushes them; GitHub then rebuilds the site.
# It never commits anything outside readings/.
#
# --auto is for the background watcher (see auto-publish.fish). It shows
# desktop notifications and is more careful: it won't push commits that touch
# anything but readings, and won't move files you're in the middle of editing.

set original_args $argv
argparse n/dry-run h/help auto -- $argv; or exit 2
set -g auto $_flag_auto # global, so the functions below can see it; empty unless --auto
if set -q _flag_help
    echo "Usage: publish-reading [--dry-run]"
    exit 0
end

function notify # notify TITLE MESSAGE: desktop pop-up, background runs only
    test -n "$auto"; and type -q notify-send
    and notify-send --app-name="Daily Reading" -- $argv 2>/dev/null
    return 0
end

function fail
    echo "✗ $argv" >&2
    notify "Reading not published" "$argv"
    exit 1
end

# Find the blog from this file's own location (realpath follows the link in
# ~/.local/bin), so the command works from any folder.
set repo (path dirname (path dirname (path resolve (status filename))))
cd $repo; or fail "Can't open $repo"

# One run at a time, so the watcher and a run you start can't collide.
if not set -q PUBLISH_READING_LOCKED
    exec env PUBLISH_READING_LOCKED=1 flock (git rev-parse --absolute-git-dir)/publish-reading.lock fish (path resolve (status filename)) $original_args
end

# Give Theoria a moment to finish writing the file that woke us.
test -n "$auto"; and sleep 3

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

# In the background, stop here unless there is something to do.
set waiting (git rev-list --count origin/main..main)
if test -n "$auto"; and test (count $readings) -eq 0 -a "$waiting" = 0
    exit 0
end

# Only main goes live, so refuse to publish from another branch.
set branch (git branch --show-current)
if test "$branch" != main
    # Background run with no new reading: you're just working on a branch.
    test -n "$auto"; and test (count $readings) -eq 0; and exit 0
    fail "The blog is on branch '$branch'. Run: git -C $repo switch main"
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
if not git fetch --quiet origin main
    if test -n "$auto"
        echo "Couldn't reach GitHub. Will try again later."
        exit 0
    end
    fail "Couldn't reach GitHub. Your reading is saved; run this again when you're online."
end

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

if test -n "$auto"
    # A push sends every waiting commit, so check that they are all readings.
    set others (git log --format= --name-only origin/main..HEAD | string match -v 'readings/*' | string match -v '')
    if test (count $others) -gt 0
        # Say so once, when a reading arrives, not on every retry.
        test (count $readings) -gt 0
        and fail "You have other unpublished commits ($others[1]). Run publish-reading yourself to publish everything."
        exit 0
    end
end

# Put your commits on top of anything new on GitHub. --autostash sets aside
# unfinished edits elsewhere in the blog and puts them back afterwards.
set behind (git rev-list --count HEAD..origin/main)
if test $behind -gt 0; and test -n "$auto"; and not git diff --quiet HEAD
    test (count $readings) -gt 0
    and fail "GitHub has newer changes and you have unsaved work in the blog. Run publish-reading yourself."
    exit 0
end
if test $behind -gt 0; and not git rebase --quiet --autostash origin/main
    git rebase --abort 2>/dev/null
    fail "Your copy and GitHub both changed the same thing. Nothing was pushed; run 'git status' in $repo."
end

git push --quiet origin main; or fail "Push failed. Your reading is saved; run this again to retry."

echo "✓ Published. Live in a minute or two: https://thecatechumensjournal.com/daily-reading/"
notify "Daily reading published" "Live in a minute or two."
