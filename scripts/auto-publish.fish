#!/usr/bin/env fish
# Turn automatic publishing of daily readings on or off.
#
#   scripts/auto-publish.fish on        publish whenever Theoria saves an export
#   scripts/auto-publish.fish off       stop, and remove everything "on" set up
#   scripts/auto-publish.fish status    is it on, and what did it do lately?
#
# "on" installs three small systemd user units (no root, nothing running in
# between):
#   publish-reading.path      watches readings/ and wakes the service
#   publish-reading.timer     tries again every 30 minutes, for when you were offline
#   publish-reading.service   runs publish-reading.fish --auto

set here (path dirname (path resolve (status filename)))
set repo (path dirname $here)
set units (set -q XDG_CONFIG_HOME; and echo $XDG_CONFIG_HOME; or echo ~/.config)/systemd/user
set names publish-reading.path publish-reading.timer

# Without a terminal nobody can answer a password prompt, so make git and ssh
# give up instead of hanging.
set quiet_git GIT_TERMINAL_PROMPT=0 "GIT_SSH_COMMAND=ssh -o BatchMode=yes"

function escape_unit # "%" is special in unit files
    string replace -a % %% -- $argv
end

switch "$argv[1]"
    case on
        # Check first that GitHub accepts a push from the background, where your
        # terminal's logins may not be available. --dry-run sends nothing.
        echo "Checking that background pushes to GitHub work..."
        if not systemd-run --user --wait --pipe --quiet --collect --working-directory=$repo \
                --setenv=PATH="$PATH" --setenv=$quiet_git[1] --setenv=$quiet_git[2] \
                git push --dry-run --quiet origin main:main
            echo "✗ Not turned on: GitHub didn't accept a push from the background." >&2
            echo "  See the message above. 'git push' must work without asking for a password." >&2
            exit 1
        end

        mkdir -p $units; or exit 1
        printf '%s\n' \
            '[Unit]' \
            'Description=Publish new daily readings to the blog' \
            'StartLimitIntervalSec=0' \
            '' \
            '[Service]' \
            'Type=oneshot' \
            "Environment=\"PATH="(escape_unit (string join : $PATH))"\"" \
            "Environment=\"$quiet_git[1]\" \"$quiet_git[2]\"" \
            "ExecStart=\""(escape_unit (command -s fish))"\" \""(escape_unit $here/publish-reading.fish)"\" --auto" \
            >$units/publish-reading.service
        printf '%s\n' \
            '[Unit]' \
            'Description=Watch for new daily readings' \
            '' \
            '[Path]' \
            "PathChanged="(escape_unit $repo/readings) \
            '' \
            '[Install]' \
            'WantedBy=default.target' \
            >$units/publish-reading.path
        printf '%s\n' \
            '[Unit]' \
            'Description=Retry publishing daily readings' \
            '' \
            '[Timer]' \
            'OnActiveSec=1min' \
            'OnUnitInactiveSec=30min' \
            'Unit=publish-reading.service' \
            '' \
            '[Install]' \
            'WantedBy=timers.target' \
            >$units/publish-reading.timer

        systemctl --user daemon-reload
        and systemctl --user enable --quiet $names
        and systemctl --user restart $names
        or exit 1
        echo "✓ On. New exports will be published automatically."

    case off
        systemctl --user disable --quiet --now $names
        rm -f $units/publish-reading.{service,path,timer}
        systemctl --user daemon-reload
        echo "✓ Off. Use publish-reading to publish by hand."

    case status
        if systemctl --user is-active --quiet publish-reading.path
            echo "Automatic publishing is ON."
        else
            echo "Automatic publishing is OFF."
        end
        echo "Recent activity:"
        journalctl --user --unit publish-reading.service --no-pager --lines 15 --output short

    case '*'
        echo "Usage: "(status filename)" on | off | status" >&2
        exit 2
end
