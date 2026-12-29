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

Switchblade for macOS and Windows has its own **Keep Awake** command. It always keeps the screen on, has no time
limit, and stops when Switchblade quits. The two work independently: turning one off does not turn off the other.

## Install

You need [Blood](https://blood-lang.org/) 0.0.25. `switchblade ext install` copies only the manifest, so build the
helper program into a folder that Switchblade searches.

macOS and Linux:

```sh
mkdir -p ~/.local/bin
blood build --release -o ~/.local/bin/switchblade-theobromine
switchblade ext install .
```

Windows, where the folder must be on `PATH`:

```powershell
blood build --release -o "$HOME\bin\switchblade-theobromine.exe"
switchblade ext install .
```

To remove it, run **Allow Sleep**, then `switchblade ext remove switchblade-theobromine`, and delete the program.

## How it works

`switchblade-theobromine on` starts a small background process that holds the operating system's own stay-awake
request. The system drops the request when that process ends, so a crash cannot leave the computer awake.

| System | Keeps the system awake | Keeps the screen on |
| --- | --- | --- |
| macOS | `PreventUserIdleSystemSleep` | `PreventUserIdleDisplaySleep` |
| Windows | `ES_SYSTEM_REQUIRED` | `ES_DISPLAY_REQUIRED` |
| Linux | `systemd-inhibit` (or `elogind-inhibit`) | `org.freedesktop.ScreenSaver` on the session bus |

Limits:

- Closing a laptop lid still puts the computer to sleep, unless your system settings say otherwise.
- On Linux, the screen stays on only if the desktop provides `org.freedesktop.ScreenSaver`. Without it the command
  says so, and you can still use "screen can rest".

## Develop

```sh
blood check && blood test && blood lint
switchblade ext validate .
```
