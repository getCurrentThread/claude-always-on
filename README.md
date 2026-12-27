# claude-always-on

Keeps one background [Claude Code](https://claude.com/claude-code) session available through Remote
Control on Windows. A watchdog checks it every five minutes and brings it back after it stops.

[한국어](README.ko.md)

![A scheduled task or NSSM service runs the watchdog, which checks the session and leaves it running, resumes it or starts it according to its state.](docs/overview.svg)

- **Scheduled task**: starts at install and runs again at logon and every five minutes.
- **Windows service**: uses NSSM to run the same watchdog from boot, under your Windows account.

## How it works

[`watchdog.ps1`](watchdog.ps1) looks up the job ID in `session-id.txt` and checks the session with
`claude agents --json --all`.

| Session state | What the watchdog does |
|---|---|
| Running, with no Remote Control drop recorded | Leaves it running |
| Running, with a Remote Control drop recorded | Stops the job with `claude stop <jobId>`, then resumes the session |
| Stopped | Continues it with `claude --bg --resume <sessionId>` |
| No matching job (including the first run) | Starts one with `claude --bg -n always-on --model haiku --add-dir $env:USERPROFILE --remote-control` and records its job ID |
| Session list unavailable or invalid | Exits so a failed lookup does not start a second session |

The session starts in your Desktop folder and can also work in your home folder through `--add-dir`.
Claude Code does not keep the home folder itself trusted for a background launch. Set `-Dir` to use
a different folder. The script's `-Name` default and its launch line control the name, model and flags.

### Remote Control restart

Claude Code writes the Remote Control connection state to the session transcript under
`~/.claude/projects/*/<sessionId>.jsonl`. The watchdog looks for the latest Remote Control message
there. A `bridge_status` line indicates a connection. An `informational` line naming Remote Control
triggers a restart and is written to `watchdog.log`.

These transcript fields are undocumented. The drop message was observed with Claude Code 2.1.353
when a session was archived from claude.ai. Other drops, such as an outage of about 30 minutes, are
assumed to leave the same kind of message. A restart interrupts work in progress. Remote Control
can reconnect on the same claude.ai URL. If the drop persists, the watchdog can retry at the next check.

### Workspace trust

If Claude Code refuses a background launch with `Workspace not trusted`, the watchdog uses Python
to set `hasTrustDialogAccepted` for that folder in `~/.claude.json`. The next check retries the
launch. This is the watchdog's only write outside its own folder. It grants trust to the Desktop
folder, or the folder you set with `-Dir`, without showing the trust dialog.

## Requirements

Windows 10 or 11, Windows PowerShell 5.1, Git, and a Windows administrator account. Sign in to
Claude Code and make sure it is installed at `%USERPROFILE%\.local\bin\claude.exe`. The scheduled
watchdog was previously checked with Claude Code 2.1.330. Python on `PATH` is used only for workspace
trust repair. The service option also needs [NSSM](https://community.chocolatey.org/packages/NSSM) on `PATH`.

## Install

Clone the repository, then choose either the scheduled task or the service.

```powershell
git clone https://github.com/getCurrentThread/claude-always-on "$env:USERPROFILE\.claude\always-on"
```

### Scheduled task

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\always-on\install.ps1"
```

[`install.ps1`](install.ps1) asks for elevation through UAC and registers `Claude Always-On` for the
current user with highest privileges. It runs the task once. The time trigger repeats from install,
and the logon trigger begins repeating after the next logon. Both repeat every five minutes.

### Windows service

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\always-on\install-nssm.ps1"
```

[`install-nssm.ps1`](install-nssm.ps1) asks for elevation and installs `ClaudeAlwaysOn` as an
automatic-start service. It asks for your Windows password and configures the service to log on as
your account so Claude Code can use your sign-in. Run the installer again after you change that
password. [`service.ps1`](service.ps1) runs the watchdog immediately and waits five minutes between
checks. The installer records its output in `install-nssm.log` because its elevated window closes
when it finishes.

### Update

Both installers run the scripts from the clone, so run `git pull --ff-only` there to update them.
Run the installer again after moving the clone. If the installation is still on the old `main`
branch, run this once in the installation folder:

```powershell
git branch -m main master
git fetch --prune origin
git branch --set-upstream-to=origin/master master
git remote set-head origin --auto
git pull --ff-only
```

## Use

Open the session from another device through Remote Control, or run `claude agents` from an elevated
prompt. Both install methods can start the daemon elevated.
Anyone who can use the session through Remote Control can run administrator commands on this PC.
A non-elevated client may show the session as `failed` or return `EPERM` from `claude logs` when it
cannot open the daemon's pipe. See [Claude Code Remote Control](https://code.claude.com/docs/en/remote-control).

The background daemon keeps the privileges it started with. If `claude --bg` already started a
non-elevated daemon, run `claude daemon stop --any` from an elevated prompt, then run
`Start-ScheduledTask 'Claude Always-On'`. Stopping the daemon ends its other background sessions too.

| File | What it holds |
|---|---|
| `session-id.txt` | The job ID. Other tools can use it to recognize the always-on job even if `/clear` changes the session ID. |
| `watchdog.log` | Remote Control drops, resumes, starts and trust repairs. This file is not rotated. |
| `service.log` | Service output, mainly watchdog errors. NSSM rotates it at 1 MB. |
| `install-nssm.log` | The last service installation transcript. |

Git ignores these runtime files.

## Uninstall

Remove the scheduled task or service, using the command for the one you installed.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\always-on\install.ps1" -Uninstall
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\always-on\install-nssm.ps1" -Uninstall
```

The session keeps running. Find its job with `claude agents` and stop it with `claude stop <jobId>`
before deleting the installation folder.

## License

MIT. See [LICENSE](LICENSE).
