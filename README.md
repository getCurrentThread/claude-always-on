# claude-always-on

Keeps one background [Claude Code](https://claude.com/claude-code) session alive on **Windows** across
logons, reboots and crashes, so there is always a session to reach through Remote Control.

A scheduled task runs `watchdog.ps1` at logon and every 5 minutes:

| The session recorded in `session-id.txt` | The watchdog |
|---|---|
| is running | does nothing |
| is running, but Remote Control has dropped | stops it with `claude stop <id>` and continues it as below |
| has stopped | continues it: `claude --bg --resume <sessionId>` |
| does not exist (first run, or the file was deleted) | starts one in the Desktop folder and records its job id: `claude --bg -n always-on --model haiku --add-dir %USERPROFILE% --remote-control` |

The session can work in your whole home folder (`--add-dir`) and can be reached from your other devices
(`--remote-control`). It lives in the Desktop folder because Claude Code does not keep the home folder
itself trusted. Change the name, model or flags on that line of `watchdog.ps1`, and the folder in its
`-Dir` parameter.

## Requirements

Windows 10/11 · Windows PowerShell 5.1 · Claude Code CLI at `%USERPROFILE%\.local\bin\claude.exe`,
signed in (last checked on 2.1.330) · an administrator account (UAC) · Python on `PATH`, used only by the trust repair below.

## Install

```powershell
git clone https://github.com/getCurrentThread/claude-always-on "$env:USERPROFILE\.claude\always-on"
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\always-on\install.ps1"
```

`install.ps1` registers the task `Claude Always-On` for the current user with highest privileges, and runs
it once. Registering such a task needs elevation, so the script asks UAC for it when it is not already
elevated. The clone is the installation: the task runs `watchdog.ps1` from that folder, so `git pull`
updates it. Run `install.ps1` again if you move the folder.

The task has two triggers, each repeating every 5 minutes: one at logon and one from the time of install.
The second is there because the first only starts repeating at the next logon.

## Elevation

The task runs elevated, so the session it starts can run administrator commands (`nssm`, service
control) without a UAC prompt. A `--bg` session runs under the Claude Code background daemon, and the
daemon keeps the token of whoever started it first. If a non-elevated `claude --bg` started the daemon
before the task did, stop it once from an elevated prompt (`claude daemon stop --any`) and run the task
again (`Start-ScheduledTask 'Claude Always-On'`).

Anyone who can reach the session through Remote Control can run administrator commands on this PC.

## Remote Control restart

After some drops, Remote Control does not reconnect by itself, though the session keeps running. Two
examples are a session archived from claude.ai and a Remote Control server that stays unreachable for
about 30 minutes. Only the session transcript, `~/.claude/projects/*/<sessionId>.jsonl`, shows this state.
Claude Code writes a `bridge_status` line there when Remote Control connects, and an `informational` line
that names Remote Control when it drops. When the last of these lines is an `informational` one, the
watchdog restarts the session. Remote Control then reconnects on the same claude.ai URL. The watchdog
logs each restart with the line that triggered it.

These transcript lines are undocumented. They were observed on Claude Code 2.1.353 for a session
archived from claude.ai, and other drops are assumed to write the same kind of line. A restart ends the
task that the session was working on. If Remote Control does not come back, the watchdog restarts the
session again at each run, every 5 minutes, until it connects.

## Trust repair

`claude --bg` does not start in a folder that Claude Code does not trust. When a start is refused with
`Workspace not trusted`, the watchdog sets `hasTrustDialogAccepted` for that one folder in
`~/.claude.json`, and the next run starts the session. This is the watchdog's only write outside its own
folder. It means that installing this tool trusts your Desktop folder (or the `-Dir` you set) without
the trust dialog.

## Files

| File | Holds |
|---|---|
| `session-id.txt` | the job id of the session (not the session id, which `/clear` changes). Other tools can read it to tell whether they run in the always-on session. |
| `watchdog.log` | one line per Remote Control drop, resume, start or trust repair, and nothing while the session is running. It is not rotated. |

Neither is committed.

## Uninstall

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\always-on\install.ps1" -Uninstall
```

This removes the task only. The session keeps running until you stop it (`claude agents` lists it); then
delete the folder.

## License

MIT
