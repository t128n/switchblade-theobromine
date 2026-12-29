# switchblade-theobromine

Keeps your computer awake from [Switchblade](https://github.com/anomalyco/switchblade), on macOS, Windows and Linux.
You can keep the screen on, or let the screen rest while the system keeps running.

| Command | What it does |
| --- | --- |
| **Toggle Keep Awake** | Turns it on with no time limit, or off |
| **Keep Awake For…** | Stays awake for `45m`, `2h` or `1h 30m`; leave it empty for no limit |
| **Allow Sleep** | Turns it off |
| **Toggle Screen Rest While Awake** | Switches between "screen stays on" (default) and "screen can rest". The choice is saved, and applies at once if Keep Awake is on |
| **Keep Awake Status** | Shows what is active and the time left |
| **Set Up Theobromine** | Opens the [install steps](#install) for the helper program |

Every change shows a large message on the screen, also when the time runs out. While Keep Awake is on, a cup sits in the
menu bar (macOS, with the time left) or in the notification area (Windows). Its menu can turn Keep Awake off, or let the
screen rest. On Linux, changes show as desktop notifications, and there is no icon.

Switchblade for macOS and Windows has its own **Keep Awake** command. It always keeps the screen on, has no time
limit, and stops when Switchblade quits. The two work independently: turning one off does not turn off the other.

## Install

It runs on macOS 15 or later with Apple silicon, Linux with glibc 2.34 or later (such as Ubuntu 22.04) on x86-64 or
ARM64, and 64-bit Windows on x86-64.

1. Install the extension:

   ```sh
   switchblade ext install github:t128n/switchblade-theobromine
   ```

2. Install its helper program. `switchblade ext install` cannot install programs, so this is a separate step.

   macOS and Linux:

   ```sh
   curl -fsSL https://github.com/t128n/switchblade-theobromine/releases/latest/download/install.sh | sh
   ```

   Windows, in PowerShell. Restart Switchblade afterwards:

   ```powershell
   irm https://github.com/t128n/switchblade-theobromine/releases/latest/download/install.ps1 | iex
   ```

If a command says "Command not found: switchblade-theobromine", the helper is missing: do step 2.

The installer checks the download against the release's checksums. It writes one file, to `~/.local/bin` on macOS and
Linux, or to `%LOCALAPPDATA%\Programs\switchblade-theobromine` on Windows, which it adds to your `Path`.

To update, repeat both steps. To remove it, run **Allow Sleep**, then
`switchblade ext remove switchblade-theobromine`, and delete the program.

## How it works

One small background process, the session, does everything: it holds the operating system's own stay-awake request and
shows the message and the icon. A command passes your request to the session, starting one if needed, and prints the
answer. The session ends when sleep is allowed again. The system drops the request when the process ends, so a crash
cannot leave the computer awake.

| Files | Contents |
| --- | --- |
| `state.blood` | What a request changes, and what the user reads. No side effects |
| `main.blood` | The command and the session |
| `host/` | What each system provides, behind `host.h`: stay awake, show a message, show an icon and wait |

| System | Keeps the system awake | Keeps the screen on |
| --- | --- | --- |
| macOS | `PreventUserIdleSystemSleep` | `PreventUserIdleDisplaySleep` |
| Windows | `ES_SYSTEM_REQUIRED` | `ES_DISPLAY_REQUIRED` |
| Linux | logind (systemd or elogind) | `org.freedesktop.ScreenSaver` on the session bus |

Limits:

- Closing a laptop lid still puts the computer to sleep, unless your system settings say otherwise.
- On Linux, the screen stays on only if the desktop provides `org.freedesktop.ScreenSaver`. Without it the command
  says so, and you can still use "screen can rest".

## Develop

You need [Blood](https://blood-lang.org/) 0.0.25. To build and install from a checkout on macOS or Linux:

```sh
blood check && blood test && blood lint
mkdir -p ~/.local/bin
blood build --release -o ~/.local/bin/switchblade-theobromine
switchblade ext install .
```

CI runs `ci/smoke.sh` and `ci/stress.sh` on macOS, Linux and Windows. The first asks the operating system whether Keep
Awake is active. The second sends commands at difficult moments.

### Release

[rel](https://github.com/t128n/rel) manages releases. Add a note with each change that users notice:

```sh
rel add "Fix the time left after a sleep"    # -f for a feature, -b for a breaking change
```

On `main`, CI keeps a release pull request open. Merge it to publish.
