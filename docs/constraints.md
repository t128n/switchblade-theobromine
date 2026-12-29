# Constraints

What the code cannot say in a name or a test. Code comments are not allowed here, except those that link to a source.

## Files

The state directory holds five files, and `main.blood` names them in `Files`.

| File | Written by | Meaning |
| --- | --- | --- |
| `session` | the session | Lock. The kernel releases it if the session dies |
| `command` | a command | Lock, held until its answer arrives, so quick key presses take turns |
| `request` | a command | The user's words |
| `answer` | the session | `ok` or `failed`, then the text for the user |
| `screen` | the session | Whether the screen can rest, kept for the next time |

A request can arrive after the session's last look and before its lock is free. The session that the command started
then finds the lock taken and leaves. That is why the old session looks once more after it releases the lock.

## The host functions

`host/host.h` declares them, and each system implements them in one file.

- Only the session calls them, from its main thread. The exception is `theobromine_start_session`, which a command calls.
- Text is UTF-8 and has no terminating NUL.
- After `theobromine_keep` refuses a request, the request before it stays active.
- `theobromine_show` does not wait for the message to go away. A new message replaces the one before.
- `theobromine_wait` notices changes in the folder from its first call on, also between calls.

## Systems

- **macOS and Windows:** an open menu must close when the folder changes, because it would hold up the answer.
- **All:** the session rereads the wall clock every minute, because the clock moves on while a laptop lid is closed.
- **macOS:** the activity in `theobromine_keep` also stops App Nap, which would delay the end of a session.
- **macOS:** AppKit aborts a process without a desktop login, for example over SSH. `on_desktop` guards every use.
- **macOS:** a new icon starts at the far left, where a full menu bar hides it. The preferred position moves it right.
- **Linux:** an `idle` lock would keep the screen on in KDE, so only "screen stays on" asks for one.
- **Windows:** a process that ends without `NIM_DELETE` leaves its icon behind.
- **Windows:** a running program cannot be replaced, so `install.ps1` stops it first.

## Switchblade and rel

- Commands run in `silent` mode: Switchblade closes, and the helper shows the result.
- An empty optional argument arrives as an empty string, so `on ` means no time limit.
- `switchblade ext install` cannot install programs, so the helper has its own installer. It also refuses tags that
  contain an `@`, which is rel's default, so `.rel.yml` sets the tag to `v`.
- `install.sh` turns Keep Awake off first, because an old session would not understand a new command.

## What is proved

`handshake_tests.blood` models `ask`, `session`, `serve` and `take`, one step for each file or lock operation. The
checker visits every order of steps for three commands and their sessions, and proves:

- each command gets the answer to its own request;
- no command waits when no session is left to answer it;
- at most one session serves at a time;
- every command is answered in the end.

The proof assumes that no process is killed, and that an answer arrives before the command gives up after 10 seconds.
It covers the model, not the operating system. Change the model together with those four functions.

Known gap: without the second assumption the proof fails, and a test pins that. If the session is stuck for more than
10 seconds, for example in a notification service that hangs:

- the next command can print the answer to the one before; or
- both sides can remove the same request, and the one that finds it gone fails. If that is the session, Keep Awake ends.

`state_tests.blood` also checks every duration from one minute to 30 days, not a sample.
