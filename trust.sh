#!/bin/bash
# Marks the home folder as trusted in ~/.claude.json, or takes that back. claude refuses `--bg --add-dir ~` unless home
# is trusted, and its own dialog trusts home for one session only. Every folder below home then counts as trusted too.
# usage: trust.sh grant     (install.sh, and watchdog.sh before it launches the session)
#        trust.sh restore   (install.sh --uninstall; does nothing unless grant changed the entry)
here=$(cd "$(dirname "$0")" && pwd)
marker=$here/home-trust.json   # which entry grant changed, and its value before
config=${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json
home=$(cd "$HOME" && pwd -P)
if [ "$1" = restore ]; then
    [ -f "$marker" ] || exit 0
    config=$(jq -r .config "$marker") home=$(jq -r .home "$marker")
fi
[ -f "$config" ] || { echo "$config not found: sign in to Claude Code first" >&2; exit 1; }

# Running sessions rewrite this file all the time. Take the lock claude itself takes (a folder, stale once claude
# stops refreshing it), so that neither side overwrites the other's change.
lock=$config.lock
find "$lock" -maxdepth 0 -mmin +1 -exec rmdir {} \; 2>/dev/null
for ((i = 0; i < 100; i++)); do
    mkdir "$lock" 2>/dev/null && locked=1 && break
    sleep 0.1
done
[ -n "$locked" ] || { echo "$config is locked, trust not changed" >&2; exit 1; }
file=$(realpath "$config")   # may be a symlink into a dotfiles folder
tmp=$file.always-on-tmp
trap 'rm -f "$tmp"; rmdir "$lock"' EXIT

now=$(jq -c --arg home "$home" '.projects[$home].hasTrustDialogAccepted' "$file") || exit 1
if [ "$1" = restore ]; then
    [ "$now" = true ] || { rm "$marker"; exit 0; }   # changed by someone else since
    value=$(jq -c .before "$marker")
else
    [ "$now" = true ] && exit 0
    value=true
    jq -n --arg config "$config" --arg home "$home" --argjson before "$now" '$ARGS.named' >"$marker" || exit 1
fi
cp -p "$file" "$tmp" &&   # keeps the permissions: the file holds account data
    jq -e --arg home "$home" --argjson value "$value" '
        if $value == null then del(.projects[$home].hasTrustDialogAccepted) | if .projects[$home] == {} then del(.projects[$home]) else . end
        else .projects[$home].hasTrustDialogAccepted = $value end' "$file" >"$tmp" &&
    mv "$tmp" "$file" || exit 1
[ "$1" = restore ] && rm "$marker"
echo "$home: hasTrustDialogAccepted $now -> $value in $config"
