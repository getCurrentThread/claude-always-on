#!/bin/bash
# macOS counterpart of watchdog.ps1: keeps one background Claude Code session alive across logins, reboots and crashes.
# Run by the LaunchAgent that install.sh registers (at login + every 5 min). Needs only what macOS 15 ships: bash 3.2, jq, perl.
# usage: watchdog.sh [dir]
set -o pipefail
here=$(cd "$(dirname "$0")" && pwd)
name=always-on
dir=${1:-$HOME/claude-always-on}   # not the Desktop: macOS asks on the Mac's own screen before a program may read it
id_file=$here/session-id.txt       # job id, not sessionId: /clear changes the sessionId

log() { local text=$*; echo "$(date +%Y-%m-%dT%H:%M:%S) ${text//$'\n'/ | }" >>"$here/watchdog.log"; }

# launchd has no time limit for a run, and a hung run would block every later check. The daemon that --bg starts
# is not affected: a child process does not inherit the alarm.
claude() { perl -e 'alarm 120; exec @ARGV; die "$ARGV[0]: $!\n"' claude "$@"; }

[ -f "$id_file" ] && id=$(tr -d '[:space:]' <"$id_file")
if [ -n "$id" ]; then
    # can't tell the state: do nothing rather than spawn a duplicate
    job=$(claude agents --json --all | jq -sr --arg id "$id" '
        if length == 1 and (.[0] | type) == "array" then .[0] else error("not a session list") end |
        map(select(.id == $id))[0] // empty | "\(.sessionId) \(.pid // "")"') ||
        { log "session list unavailable, nothing done"; exit 1; }
    read -r session pid <<<"$job"
fi
if [ -n "$pid" ]; then
    # Remote Control state is only visible in the transcript: a "bridge_status" line when it connects, an
    # "informational" line naming it when it drops. A dropped link never comes back without a restart.
    IFS=$'\t' read -r subtype content < <(
        cat "${CLAUDE_CONFIG_DIR:-$HOME/.claude}"/projects/*/"$session.jsonl" 2>/dev/null |
            grep -E '"subtype":"(bridge_status|informational)"' |
            jq -Rr '(fromjson | select(.content | test("remote.control"; "i")) | [.subtype, .content] | @tsv)?' | tail -1)
    [ "$subtype" = informational ] || exit 0   # alive and reachable
    log "remote control dropped ($content), stop -> $(claude stop "$id" 2>&1)"
fi

mkdir -p "$dir" && cd "$dir" || exit 1
trust=$("$here/trust.sh" grant 2>&1)   # --add-dir ~ needs it, and ~/.claude.json can lose its trust entries
[ -n "$trust" ] && log "trust -> $trust"

# A just-crashed session is respawned by the built-in daemon within ~20s; if we race it, the extra
# copy ends up in state "failed" and is harmless.
if [ -n "$session" ]; then
    log "resume -> $(claude --bg --resume "$session" 2>&1)"   # extra flags would make --bg start a copy instead of continuing it
else
    out=$(claude --bg -n "$name" --model haiku --add-dir "$HOME" --remote-control 2>&1)   # kept across wake
    [[ $out =~ backgrounded[^0-9a-f]+([0-9a-f]{8}) ]] && echo "${BASH_REMATCH[1]}" >"$id_file"
    log "create -> $out"
fi
