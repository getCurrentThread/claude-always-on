#!/bin/bash
# macOS counterpart of install.ps1: registers the LaunchAgent that runs watchdog.sh from this folder (at login + every
# 5 min) for the current user, and runs it once. --uninstall removes the agent and the trust that trust.sh granted.
# usage: install.sh [--dir DIR] [--label LABEL] [--uninstall]
set -eo pipefail
here=$(cd "$(dirname "$0")" && pwd)
label=io.github.getcurrentthread.claude-always-on
dir=$HOME/claude-always-on
while [ $# -gt 0 ]; do
    case $1 in
        --dir) mkdir -p "$2"; dir=$(cd "$2" && pwd); shift 2 ;;
        --label) label=$2; shift 2 ;;
        --uninstall) uninstall=1; shift ;;
        *) sed -n '/^# usage/s/^# //p' "$0" >&2; exit 2 ;;
    esac
done
agent=gui/$UID/$label
plist=$HOME/Library/LaunchAgents/$label.plist

if [ -n "$uninstall" ]; then
    rm -f "$plist"
    launchctl bootout "$agent" || true   # the session, session-id.txt and the log stay
    "$here/trust.sh" restore
    exit
fi

for tool in claude jq; do
    command -v $tool >/dev/null || { echo "$tool is not on PATH" >&2; exit 1; }
done
cat <<EOF
This marks your home folder ($HOME) as trusted in Claude Code, because the session gets access to all of it.
Every folder below home then counts as trusted in every Claude Code session: a repository you clone there can run its
hooks and settings without the trust dialog. "install.sh --uninstall" takes this back.
EOF
"$here/trust.sh" grant   # watchdog.sh repeats it before a launch, in case the entry got lost
mkdir -p "$(dirname "$plist")"
# launchd starts jobs with a bare PATH and none of the shell profile's variables. Keep the PATH that finds claude (and
# whatever the session's hooks and MCP servers run), and the home and config folder that this install is for.
jq -n --arg label "$label" --arg script "$here/watchdog.sh" --arg dir "$dir" --arg log "$here/watchdog.log" '{
    Label: $label,
    ProgramArguments: ["/bin/bash", $script, $dir],
    EnvironmentVariables: (env | {PATH, HOME, CLAUDE_CONFIG_DIR} | map_values(strings)),
    RunAtLoad: true,
    StartInterval: 300,
    StandardOutPath: $log,
    StandardErrorPath: $log
}' | plutil -convert xml1 -o "$plist" -
launchctl bootout "$agent" 2>/dev/null || true   # an earlier install
launchctl bootstrap "gui/$UID" "$plist"
echo "Installed $label. What it does is written to $here/watchdog.log."
