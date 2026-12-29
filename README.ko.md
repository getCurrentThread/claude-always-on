# claude-always-on

Windows와 macOS에서 [Claude Code](https://claude.com/claude-code) 백그라운드 세션 하나를
Remote Control로 계속 사용할 수 있게 합니다. 감시 스크립트가 5분마다 세션을 확인하고,
멈춘 세션을 다시 이어서 실행합니다.

[English](README.md)

![예약 작업, NSSM 서비스 또는 LaunchAgent가 감시 스크립트를 실행합니다. 감시 스크립트는 상태에 따라 세션을 유지하거나 재개하거나 새로 시작합니다.](docs/overview.ko.svg)

- **예약 작업**은 설치할 때 처음 실행되며, 로그온할 때와 5분마다 다시 실행됩니다.
- **Windows 서비스**는 NSSM을 통해 부팅 시점부터 같은 감시 스크립트를 사용자 계정으로 실행합니다.
- **LaunchAgent**(macOS)는 설치할 때 처음 실행되며, 로그인할 때와 5분마다 다시 실행됩니다.

## 동작 방식

[`watchdog.ps1`](watchdog.ps1)(macOS에서는 [`watchdog.sh`](watchdog.sh))은 `session-id.txt`에서
작업 ID를 읽고 `claude agents --json --all`로 세션 상태를 확인합니다.

| 세션 상태 | 감시 스크립트의 동작 |
|---|---|
| 실행 중이며 Remote Control 연결 끊김 기록이 없음 | 실행 중인 세션을 그대로 둡니다. |
| 실행 중이며 Remote Control 연결 끊김 기록이 있음 | `claude stop <jobId>`로 작업을 중지한 뒤 세션을 재개합니다. |
| 중지됨 | `claude --bg --resume <sessionId>`로 세션을 재개합니다. |
| 일치하는 작업 없음(첫 실행 포함) | `claude --bg -n always-on --model haiku --add-dir <홈 폴더> --remote-control`로 세션을 시작하고 작업 ID를 기록합니다. |
| 세션 목록을 가져올 수 없거나 목록이 유효하지 않음 | 중복 세션을 만들지 않도록 이번 실행을 종료합니다. |

세션은 바탕 화면 폴더에서 시작하며, `--add-dir` 덕분에 홈 폴더에서도 작업할 수
있습니다. Claude Code는 백그라운드 실행 시 홈 폴더 자체에 대한 신뢰 설정을 유지하지
않습니다. 다른 폴더를 쓰려면 `-Dir`을 지정하세요. 이름, 모델, 옵션은 스크립트의
`-Name` 기본값과 세션을 시작하는 명령에서 바꿀 수 있습니다.

macOS에서는 바탕 화면 대신 `~/claude-always-on`에서 시작합니다. 프로그램이 바탕 화면을 읽으려
하면 macOS가 Mac 화면에 허용 여부를 묻기 때문입니다. 다른 폴더를 쓰려면
`install.sh --dir <폴더>`를 사용하세요.

### Remote Control 재연결

Claude Code는 `~/.claude/projects/*/<sessionId>.jsonl` 아래의 세션 기록에 Remote Control
연결 상태를 남깁니다. 감시 스크립트는 그중 가장 최근 메시지를 봅니다. `bridge_status`는
연결을 나타냅니다. Remote Control을 언급하는 `informational` 메시지가 있으면 세션을
다시 시작하고 그 내용을 `watchdog.log`에 기록합니다.

이 기록 필드는 공식 문서에 나와 있지 않습니다. 연결 끊김 메시지는 Claude Code 2.1.353에서
claude.ai로 세션을 보관 처리했을 때 확인했습니다. 약 30분간의 장애처럼 다른 원인으로
연결이 끊기는 경우에도 같은 종류의 메시지가 남는다고 가정합니다. 세션을 다시 시작하면
진행 중인 작업은 중단됩니다. Remote Control은 기존 claude.ai URL로 다시 연결될 수
있으며, 끊김이 계속되면 다음 점검에서 다시 시도할 수 있습니다.

### 작업 폴더 신뢰

Windows에서 Claude Code가 `Workspace not trusted` 메시지와 함께 백그라운드 실행을 거부하면,
감시 스크립트는 Python으로 `~/.claude.json`에서 해당 폴더의 `hasTrustDialogAccepted`를
설정합니다. 다음 점검에서 세션 시작을 다시 시도합니다. 감시 스크립트가 자체 폴더
밖에 쓰는 경우는 이때뿐입니다. 신뢰 확인 창을 띄우지 않고 바탕 화면 폴더 또는
`-Dir`로 지정한 폴더를 신뢰하도록 설정합니다.

macOS에서는 설치 프로그램이 **홈 폴더**를 신뢰하도록 설정하고, 이 항목이 사라졌으면 감시
스크립트가 세션을 시작하기 전에 다시 설정합니다. Claude Code 2.1.352는 신뢰하지 않는 홈 폴더를
`--add-dir`로 받지 않고, 신뢰 확인 창에서 홈 폴더를 허용해도 그 세션에만 적용하기 때문입니다.
이렇게 설정하면 **홈 아래의 모든 폴더가 모든 Claude Code 세션에서 신뢰된 것으로 처리됩니다.** 홈
아래에 복제한 저장소는 신뢰 확인 창 없이 자체 훅과 설정을 실행할 수 있습니다.

[`trust.sh`](trust.sh)는 Claude Code가 쓰는 것과 같은 잠금을 잡고 `~/.claude.json`에서 이 항목
하나만 바꿉니다. 제거할 때 되돌릴 수 있도록 이전 값은 `home-trust.json`에 남깁니다. 홈 폴더 밖의
폴더를 `--dir`로 지정했다면 이 설정이 적용되지 않으므로, 그 폴더에서 `claude`를 한 번 실행해
신뢰 확인 창에서 허용하세요.

## 요구 사항

Windows 10 또는 11, Windows PowerShell 5.1, Git, Windows 관리자 계정이 필요합니다.
Claude Code에 로그인하고 `%USERPROFILE%\.local\bin\claude.exe`에 설치되어 있는지 확인하세요.
예약 작업의 감시 동작은 Claude Code 2.1.330에서 확인한 바 있습니다. `PATH`에 있는
Python은 작업 폴더의 신뢰 설정을 복구할 때만 사용합니다. 서비스로 설치하려면
[NSSM](https://community.chocolatey.org/packages/NSSM)도 `PATH`에 있어야 합니다.

macOS에서는 macOS 15 이상(스크립트가 쓰는 `jq`가 포함되어 있음)과 Git이 필요하고, 로그인한 Claude
Code가 `PATH`에 있어야 합니다. 관리자 계정은 필요하지 않습니다. macOS 27(Apple silicon)과 Claude
Code 2.1.352에서 확인했습니다.

## 설치

Windows에서는 저장소를 복제한 뒤 예약 작업이나 서비스 중 하나를 선택하세요. macOS는
[macOS](#macos) 항목을 보세요.

```powershell
git clone https://github.com/getCurrentThread/claude-always-on "$env:USERPROFILE\.claude\always-on"
```

### 예약 작업

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\always-on\install.ps1"
```

[`install.ps1`](install.ps1)은 UAC로 관리자 권한을 요청한 뒤 현재 사용자에 대해
`Claude Always-On`을 최고 권한으로 등록하고 한 번 실행합니다. 시간 트리거는 설치
직후부터, 로그온 트리거는 다음 로그온부터 각각 5분 간격으로 반복 실행됩니다.

### Windows 서비스

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\always-on\install-nssm.ps1"
```

[`install-nssm.ps1`](install-nssm.ps1)은 관리자 권한을 요청하고 `ClaudeAlwaysOn`을
자동으로 시작되는 서비스로 설치합니다. Windows 비밀번호를 입력하면 서비스가 사용자
계정으로 로그온하도록 설정하므로, Claude Code에서 그 계정의 로그인 상태를 사용할 수
있습니다. 비밀번호를 바꾼 뒤에는 설치 프로그램을 다시 실행하세요.
[`service.ps1`](service.ps1)은 감시 스크립트를 즉시 실행한 뒤 다음 점검까지 5분
기다립니다. 관리자 권한 창은 설치가 끝나면 닫히므로 설치 출력은 `install-nssm.log`에
남습니다.

### macOS

```sh
git clone https://github.com/getCurrentThread/claude-always-on ~/.claude/always-on
~/.claude/always-on/install.sh
```

[`install.sh`](install.sh)는 현재 사용자에 대해 LaunchAgent
`io.github.getcurrentthread.claude-always-on`을 등록하고 한 번 실행합니다. launchd는 최소한의 환경
변수로 작업을 시작하므로, 설치할 때 터미널의 `PATH`(설정했다면 `CLAUDE_CONFIG_DIR`도)를 함께
저장합니다. `claude`의 설치 위치가 바뀌면 설치 프로그램을 다시 실행하세요. macOS는 백그라운드
작업이 바탕 화면, 문서, 다운로드 폴더를 읽지 못하게 막으므로 저장소를 그 안에 복제하지 마세요.

로그인 정보가 사용자의 로그인 키체인에 있으므로 부팅 시점이 아니라 로그인한 뒤에 실행됩니다. Mac이
잠자는 동안에는 세션이 동작하지 않습니다. launchd는 그동안 놓친 점검을 건너뛰고, 깨어난 뒤 5분 안에
다음 점검을 실행합니다.

### 업데이트

모든 설치 방식이 복제한 저장소의 스크립트를 실행합니다. 해당 폴더에서
`git pull --ff-only`로 업데이트하세요. 폴더를 옮겼다면 설치 프로그램을 다시 실행하세요.
기존 설치가 아직 `main` 브랜치를 사용한다면 설치 폴더에서 다음 명령을 한 번 실행하세요.

```powershell
git branch -m main master
git fetch --prune origin
git branch --set-upstream-to=origin/master master
git remote set-head origin --auto
git pull --ff-only
```

## 사용

다른 기기에서 Remote Control로 세션을 열거나, 관리자 권한 터미널에서 `claude agents`를
실행하세요. 두 설치 방식 모두 데몬을 관리자 권한으로 시작할 수 있습니다. Remote
Control로 이 세션에 접속할 수 있는 사람은 이 PC에서 관리자 명령을 실행할 수 있습니다.
관리자 권한이 없는 클라이언트는 데몬의 파이프를 열지 못해 세션을 `failed`로 표시하거나
`claude logs`에서 `EPERM`을 반환할 수 있습니다.
[Claude Code Remote Control](https://code.claude.com/docs/en/remote-control) 문서를 참고하세요.

macOS에서는 아무 터미널에서나 `claude agents`를 실행하면 됩니다. 세션은 관리자 권한이 아니라 사용자
권한으로 실행되며, Remote Control로 접속한 사람도 같은 권한을 갖습니다. 세션이 바탕 화면, 문서,
다운로드 폴더를 처음 열 때 macOS가 Mac 화면에 허용 여부를 물을 수 있습니다. 바로 점검하려면 다음
명령을 실행하세요.

```sh
launchctl kickstart gui/$UID/io.github.getcurrentthread.claude-always-on
```

Windows에서 백그라운드 데몬은 기동할 때의 권한을 계속 사용합니다. `claude --bg`가 이미 일반
권한으로 데몬을 시작했다면, 관리자 권한 터미널에서 `claude daemon stop --any`를
실행한 뒤 `Start-ScheduledTask 'Claude Always-On'`을 실행하세요. 데몬을 중지하면
데몬이 관리하던 다른 백그라운드 세션도 종료됩니다.

| 파일 | 내용 |
|---|---|
| `session-id.txt` | 작업 ID. `/clear`로 세션 ID가 바뀌어도 다른 도구가 이 ID로 상시 실행 작업을 식별할 수 있습니다. |
| `watchdog.log` | Remote Control 끊김, 세션 재개·시작, 신뢰 설정 복구 기록. macOS에서는 감시 스크립트의 오류도 기록합니다. 로그 순환을 하지 않습니다. |
| `home-trust.json` | macOS에서 바꾼 신뢰 항목과 이전 값. |
| `service.log` | 서비스 출력. 주로 감시 스크립트의 오류이며, NSSM이 1MB마다 로그를 순환합니다. |
| `install-nssm.log` | 마지막 서비스 설치 기록. |

실행 중에 생성되는 이 파일들은 Git의 추적 대상에서 제외됩니다.

## 제거

설치한 방식에 해당하는 명령으로 예약 작업, 서비스 또는 LaunchAgent를 제거하세요.

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\always-on\install.ps1" -Uninstall
powershell -NoProfile -ExecutionPolicy Bypass -File "$env:USERPROFILE\.claude\always-on\install-nssm.ps1" -Uninstall
```

```sh
~/.claude/always-on/install.sh --uninstall
```

macOS에서는 이 도구가 바꾼 홈 폴더의 신뢰 항목도 함께 되돌립니다.

세션은 계속 실행됩니다. 설치 폴더를 삭제하기 전에 `claude agents`로 작업을 찾아
`claude stop <jobId>`로 중지하세요.

## 라이선스

MIT. [LICENSE](LICENSE)를 참고하세요.
