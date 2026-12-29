#!/bin/bash
# Runs the macOS scripts under a real but temporary LaunchAgent, with a stand-in claude and a temporary home.
# The real home, ~/.claude.json and Claude Code sessions are not used. usage: tests/macos.sh
# shellcheck disable=SC2329  # the functions are called through check and eventually
set -u
repo=$(cd "$(dirname "$0")/.." && pwd)
root=$(cd "$(mktemp -d)" && pwd -P)
label=test.claude-always-on.$$
export HOME=$root/home PATH=$root/bin:$PATH
unset CLAUDE_CONFIG_DIR
app="$HOME/always on"   # the space checks the quoting
state=$HOME/stand-in
mkdir -p "$app" "$state" "$root/bin" "$HOME/.claude/projects/p"
cp "$repo"/{install,watchdog,trust}.sh "$app"
echo '{"numStartups": 7, "name": "한글", "projects": {"/other": {"hasTrustDialogAccepted": false}}}' >"$HOME/.claude.json"
chmod 600 "$HOME/.claude.json"
cp "$HOME/.claude.json" "$root/before.json"

cat >"$root/bin/claude" <<'EOF'
#!/bin/bash
# One job whose session is a plain `sleep`. $state/list, if present, replaces the session list.
state=$HOME/stand-in
echo "$*" >>"$state/calls"
case $1 in
    agents)
        [ -f "$state/list" ] && { cat "$state/list"; exit; }
        [ -f "$state/pid" ] || { echo '[]'; exit; }
        pid=$(cat "$state/pid"); kill -0 "$pid" 2>/dev/null || pid=null
        jq -n --argjson pid "$pid" '[{pid: 1, sessionId: "other", kind: "interactive"},
            {id: "abcd1234", sessionId: "session-1", pid: $pid} | with_entries(select(.value != null))]' ;;
    stop) kill -9 "$(cat "$state/pid")" ;;
    --bg)
        jq -e --arg home "$HOME" '.projects[$home].hasTrustDialogAccepted' "$HOME/.claude.json" >/dev/null ||
            { echo "Added folder not trusted: $HOME"; exit 1; }
        rm -f "$state/pid"   # like the real one, return only once the session has detached: launchd ends the job's group
        perl -MPOSIX -e 'POSIX::setsid(); open F, ">", shift; print F $$; close F; exec "sleep", "600"' "$state/pid" \
            >/dev/null 2>&1 </dev/null &
        until [ -s "$state/pid" ]; do sleep 0.05; done
        echo "backgrounded · abcd1234 · always-on (idle)" ;;
esac
EOF
chmod +x "$root/bin/claude"

cleanup() {
    launchctl bootout "gui/$UID/$label" 2>/dev/null
    [ -f "$state/pid" ] && kill -9 "$(cat "$state/pid")" 2>/dev/null
    rm -rf "$root"
}
trap cleanup EXIT

failed=0
check() { local what=$1; shift; if "$@"; then echo "ok    $what"; else echo "FAIL  $what"; failed=1; fi; }
eventually() { local i; for ((i = 0; i < 150; i++)); do "$@" 2>/dev/null && return; sleep 0.2; done; return 1; }
alive() { kill -0 "$(cat "$state/pid")" 2>/dev/null; }
launches() { [ "$(grep -c '^--bg' "$state/calls")" = "$1" ]; }
runs() { [ "$(launchctl print "gui/$UID/$label" | awk '$1 == "runs" {print $3}')" -ge "$1" ] && idle; }
idle() { launchctl print "gui/$UID/$label" | grep -q 'state = not running'; }
loaded() { launchctl print "gui/$UID/$label" >/dev/null 2>&1; }
watchdog() { "$app/watchdog.sh" "$HOME/work" 2>/dev/null; }
trusted() { [ "$(jq -c --arg home "$HOME" '.projects[$home].hasTrustDialogAccepted' "$HOME/.claude.json")" = "$1" ]; }
same_config() { [ "$(jq -S . "$HOME/.claude.json")" = "$(jq -S . "$root/before.json")" ]; }

"$app/install.sh" --label "$label" --dir "$HOME/work" >"$root/install.log" || cat "$root/install.log"
check "install says that everything below home becomes trusted" grep -q 'Every folder below home then counts as trusted' "$root/install.log"
check "home is trusted right after install" trusted true
check "launchd starts the session at install" eventually alive
check "the job id is saved" eventually grep -qx abcd1234 "$app/session-id.txt"
check "the config keeps its permissions" [ "$(stat -f %Lp "$HOME/.claude.json")" = 600 ]
check "the first run ends, the session stays" eventually runs 1
check "launchd runs the check every five minutes" grep -q 'run interval = 300 seconds' <(launchctl print "gui/$UID/$label")

launchctl kickstart "gui/$UID/$label"
check "a second check runs" eventually runs 2
check "it does not start a duplicate" launches 1

kill -9 "$(cat "$state/pid")"
launchctl kickstart "gui/$UID/$label"
check "a killed session comes back" eventually alive
check "it is resumed, not recreated" grep -qx -- '--bg --resume session-1' "$state/calls"
eventually runs 3

kill -9 "$(cat "$state/pid")"
for list in '' 'not json' '{"error": 1}' '[{"id": "abcd1234"'; do
    printf '%s' "$list" >"$state/list"
    watchdog
    check "no launch when the session list is '$list'" launches 2
done
rm "$state/list"
watchdog
check "the next good check resumes" launches 3

transcript=$HOME/.claude/projects/p/session-1.jsonl
echo '{"type":"system","subtype":"bridge_status","content":"/remote-control is active"}' >"$transcript"
echo '{"type":"system","subtype":"informational","content":"something else"}' >>"$transcript"
echo '{"type":"system","subtype":"informational","content":"Remote Con' >>"$transcript"   # a line still being written
watchdog
check "a connected session is left alone" launches 3
printf '\n%s\n' '{"type":"system","subtype":"informational","content":"Remote Control disconnected"}' >>"$transcript"
watchdog
check "a dropped Remote Control link stops the job" grep -qx 'stop abcd1234' "$state/calls"
check "and resumes it" launches 4

"$app/install.sh" --label "$label" --dir "$HOME/work" >/dev/null
check "installing again works" eventually runs 1

"$app/install.sh" --label "$label" --uninstall >/dev/null
check "uninstall unloads the agent" eventually eval '! loaded'
check "uninstall removes the plist" [ ! -e "$HOME/Library/LaunchAgents/$label.plist" ]
check "uninstall leaves the session running" alive
check "uninstall restores the config" same_config

kill -9 "$(cat "$state/pid")"
watchdog
check "a launch renews lost trust" alive
"$app/trust.sh" restore >/dev/null
check "and that is restored too" same_config

"$app/trust.sh" grant >/dev/null
rm "$app/home-trust.json"
"$app/trust.sh" grant
"$app/trust.sh" restore
check "trust that was there before is not taken away" trusted true

[ $failed = 0 ] || { echo "--- watchdog.log"; cat "$app/watchdog.log"; echo "--- calls"; cat "$state/calls"; }
exit $failed
