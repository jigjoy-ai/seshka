# seshka

**Kill what Claude Code left behind.**

Claude Code sessions end. The dev servers, watchers and emulators they started don't.
seshka is a free macOS menu bar app, and a command on Linux, that finds them and kills them.

![seshka listing 27 leftover processes from 7 closed sessions, and the same popover after killing them: Freed 5.6 GB](docs/screenshot.png)

**[Download for macOS](https://seshka.dev/download/Seshka.dmg)** · [Linux](#linux) · [Documentation](https://seshka.dev/docs) · [Questions and answers](https://seshka.dev/docs#faq)

## Install

Download the disk image, open it and drag Seshka to Applications. It needs macOS 14 or later, on Apple silicon or Intel.

The app is signed and notarized, and keeps itself up to date: it downloads a new version in the background, tells you
with a notification and a red dot on its icon, and installs it when you click Restart now or the next time it quits.

The doll in the menu bar is open while something is left behind, and closed when your Mac is clean. The first time it
runs, a short tour shows where it lives and what each tab does.

On Linux it is one line: see [Linux](#linux).

## What it does

**Leftover processes**

- Finds every process started by a Claude Code session that has since closed, and groups them by session, with their
  ports, memory and age. A session that worked in several git worktrees gets a group for each.
- Catches browsers left open by Playwright and other automation, each as one row, and what lost its parent on the way:
  a script that detached itself, an ssh tunnel, a `tail -f`.
- Does the same for Codex: what a closed Codex session left running is listed next to Claude Code's, under its own
  heading.
- Kills one process, one session's worth, or all of them, and tells you how much memory came back.
- Skips what you protect. A process whose command contains one of your protected words is never killed in bulk.

**Open sessions**

- Shows every open session, Claude Code's and Codex's: whether it is working or idle, for how long, and what it has
  running.
- Tells Claude Code or Codex inside an app from a session in your terminal. A conversation an app holds (the Build
  tab in JigJoy, say) is listed under the app's name and comes back there, not in a terminal. An agent the app runs
  for itself keeps no conversation, so it is never ended for waiting and has no way back.
- Ends idle sessions in one click, or on its own once they have waited longer than you allow (two hours unless you
  change it; off until you turn it on).
- Brings back a session it ended. Each one stays listed with a Resume button that opens a terminal in its folder with
  `claude --resume` or `codex resume` running.

**Plan limits**

- Shows how much of your Claude plan's 5-hour and weekly limits is used, in one line above the tabs, on the Mac. With
  the [plugin](#the-claude-code-plugin) they move with every answer Claude gives; without it they are the ones Claude
  Code last saved on this Mac. A weekly limit of a single model, where your plan has one, gets a bar too; that one always
  comes from what Claude Code saved. A number over an hour old turns gray and says how old; when there are none, there is
  no line.

**Disk**

- Shows what sessions left on disk and removes it when you click: the worktrees Claude Code made for its agents, the
  scratch files of closed sessions, and caches that fill up again by themselves (Gradle, pnpm, Yarn, Homebrew downloads
  and others). Only caches a tool refills on its own are offered, so clearing one never leaves something broken.

**Lid closed**

- Keeps the Mac awake with its lid closed while a session is working, and lets it sleep when the last one finishes.
  Off until you turn it on.
- Counts work left in the background too: subagents, a test run, a script that runs `claude -p`. A dev server that only
  waits does not keep the Mac awake.

**History**

- Lists what it killed in the last 14 days and why: you clicked, a session sat idle past your limit, or a session ended
  and its leftovers went with it. Each entry names the process, its port and the session it belonged to, and is marked
  AUTO when seshka acted on its own.

**The week in numbers**

- Keeps count of what it cleaned up over the last week and makes a picture of it to share: memory freed, processes
  killed, sessions ended, disk cleaned. Only the numbers are on it.

## Linux

    curl -fsSL https://seshka.dev/install.sh | sh

That puts one file, `seshka`, in `~/.local/bin`. It is complete in itself: nothing else is installed, and it runs on
any distribution, on x86-64 and arm64. Run the same line again to update it.

There is no menu bar on a server, so on Linux seshka is a command:

    seshka                  what closed sessions left running, and the sessions that are open
    seshka clean            kill what was left running, except protected processes
    seshka clean --here     only what was left in this folder
    seshka kill <pid>       kill one process
    seshka end <pid>        end an open session; `seshka ended` gives the command that resumes it
    seshka recap            what seshka cleaned up in the last week: memory, processes, sessions, disk
    seshka disk             worktrees, scratch files and caches that sessions left on disk
    seshka protect <word>   never kill in bulk a process whose command has this word

What the Mac app does by itself while it sits in the menu bar, `seshka watch` does as a service. To have it clean
up on its own, with nothing else to set up:

    seshka service install --clean-leftovers 10 --end-idle 120

Each switch is off unless you name it:

- `--clean-leftovers 10` kills whatever closed sessions left running, once it has been left for ten minutes
  (`0` for at once). It needs no plugin, and covers Codex and sessions that crashed.
- `--clean-ended` kills what a session left running the moment it ends. It needs the plugin, below.
- `--end-idle 120` ends sessions that have waited for two hours. `seshka ended` says how to resume each.

Protected processes are never killed by any of them. The service is your own (`systemctl --user`), needs no root,
and logs what it did to `journalctl --user -u seshka`. `seshka service remove` takes it away.

It finds processes the same way as on a Mac, reading `/proc` instead of asking `ps`. The Claude Code plugin works
with it unchanged. Keeping the machine awake and the picture to share are only in the Mac app.

The Linux version is new. It was tested in containers (Ubuntu, Debian, Alpine) against a stand-in for Claude Code,
not yet through weeks of real use. If it misses a process or lists one that is not a session's,
[open an issue](https://github.com/jigjoy-ai/seshka/issues).

## The Claude Code plugin

seshka works on its own. With its plugin, Claude Code and seshka also talk to each other:

- **A session's leftovers are killed when it ends.** Claude Code tells seshka which session has just ended, and seshka
  kills what that session left running, except what you protected. This is a switch in Settings, off until you turn it on.
- **Claude knows what was left behind.** When a session starts in a folder where earlier sessions left something
  running, Claude is told: which process, on which port, for how long. It no longer wonders why port 3000 is taken.
- **The plan's limits keep up.** With every answer Claude gives, the line above the tabs moves. This one needs seshka
  0.8.5 and Claude Code 2.1.287 or newer.
- **Two commands.** `/seshka:status` lists what closed sessions left running, and `/seshka:clean` kills it. Add `here`
  for this project only.

Install it from inside Claude Code:

    /plugin install seshka --marketplace jigjoy-ai/seshka

or from a terminal:

    claude plugin marketplace add jigjoy-ai/seshka
    claude plugin install seshka@seshka

Claude Code does not update it by itself. To update it, then run `/reload-plugins` in the sessions you have open:

    claude plugin marketplace update seshka
    claude plugin update seshka@seshka

The plugin is three small shell scripts and one small JavaScript file in [`claude-plugin`](claude-plugin). When a session ends it leaves an empty
file named after the session in `~/Library/Application Support/Seshka/ended` (`~/.local/share/seshka/ended` on
Linux), which seshka watches. When one starts it reads the list seshka writes after every scan. The JavaScript
file writes the limits into `limits.json` in the same folder, on the Mac only. The commands run
seshka's own command line. It needs seshka 0.6.0 or newer. On Linux the first two need `seshka watch` running.

A session ended by `kill -9`, or by Claude Code crashing, never gets to say so. What it left is found the way seshka
has always found it, and waits on the Leftover tab.

## How it works

Claude Code sets `CLAUDECODE=1` in the environment of everything it starts, along with the ID of the session
and of its own process. seshka reads those from your running processes. A process is a leftover once the
Claude Code process that started it is gone.

Some apps keep their environment unreadable, Chrome among them. So seshka also counts whatever a marked
process started: a browser opened by Playwright shows up next to the Playwright process that opened it.
An app's helper processes are folded into one row with the app, and go when you kill it.

macOS hides the environment of its own programs too (`/bin/bash`, `/usr/bin/ssh`, `/usr/bin/tail`). For those,
seshka goes by two other traces. Claude Code sends each command's output to a file in a folder named after the
session, so a process still writing there says whose it is. And the marker is handed down from parent to child,
so a parent whose child shows it had it too: the script that keeps restarting a server is listed with the server.

The last trace is the process group. Claude Code starts every command in a group of its own, and whatever the
command starts stays in it, even with no parent, no marker and its output sent elsewhere. seshka asks macOS to
say when an open session starts a command, notes the group then, and knows the process later. This only works
for commands started while seshka is running, and not for a program that leaves its group on purpose, as
`ssh -f` and other daemons do. Those cannot be told from any other process, and are not listed.

Codex puts the ID of its session, which it calls a thread, in `CODEX_THREAD_ID` on every command it runs, and
gives each command a process group of its own as well. seshka reads both the same way. When Codex is closed
while a command is running, by closing its terminal for one, what it started without a terminal of its own
keeps running; that is what gets listed. An open Codex session shows whether it is working or waiting, read
from the conversation Codex keeps in `~/.codex/sessions`. It counts as waiting from the last thing written to
that conversation, and idle Codex sessions are ended like Claude Code's, by click or automatically;
`codex resume` brings one back. The background server of the Codex app is not treated as a session; a server an
app starts for itself is, as that app's. A window closed while Codex is working does not stop the work: the server
goes on with it and keeps what it started until the turn ends. That shows on the Sessions tab under Codex, with a
button to kill it, and not as leftover.

On disk, nothing is removed without a click, and nothing that is in use is offered: not a worktree a session or
a process runs in, not the scratch files of a session that is open or wrote to them within the hour. A worktree
with uncommitted changes goes to the Trash instead of being deleted, and removing a worktree never removes its
branch.

Closing the lid puts a Mac to sleep whatever is running, and the one setting that changes that, `pmset disablesleep`,
takes root. So the first time you turn on "Keep working with the lid closed", seshka asks for your password and adds
a rule to sudo, in `/etc/sudoers.d/seshka-lid`, that allows exactly `pmset disablesleep 1` and `pmset disablesleep 0`
without one. It switches sleep off only while a session is working, and back on about a minute after the last one
stops, when the battery falls below the level you set, when the Mac runs hot, and when seshka quits. A Mac whose lid
is closed at that moment is then put to sleep. If seshka is killed while sleep is off, it puts it back the next time
it starts; a restart of the Mac does too. Settings has a button that removes the rule again.

What seshka cleans up is counted per day in `~/Library/Application Support/Seshka/history.json`. Only numbers are
kept there, never a name, a command or a path. The picture made from them stays on your Mac until you share it.

What it killed and why is kept next to it, in `cleanups.json`, for the History tab: the command, its port and memory,
the title of the session it belonged to, the time and the reason. Entries older than 14 days are dropped, the file is
readable by you alone, and Clear on the History tab empties it.

Nothing about your sessions leaves your Mac. The only thing seshka fetches is its own update.

## Questions

**Will it kill something I still need?** Only what you click, unless you turn on one of the two automatic switches.
Nothing an open session is running is ever on the Leftover tab, and protected processes are skipped by every bulk kill.
Whatever it does kill is listed on the History tab with the reason.

**Is a killed session lost?** No. The conversation stays where Claude Code or Codex keeps it. The Resume button, or
`claude --resume` (`codex resume` for Codex), brings it back.

**Does it work with Codex, Cursor or other agents?** With Claude Code and Codex. Codex ends most of what it started
by itself about a minute after its window closes, so there is less to find. The plugin and cleaning up the moment a
session ends are for Claude Code only.

**How do I remove it?** Quit it and drag it to the Trash. If you used "Keep working with the lid closed", remove its
rule first with the button in Settings.

More in the [documentation](https://seshka.dev/docs#faq).

## Build it yourself

    scripts/build.sh
    open build/Seshka.app

For Linux, with Docker running: `scripts/build-linux.sh` leaves both programs in `dist/linux`, and
`scripts/try-linux.sh` checks one inside a container.

The code is one Swift package. `Sources/Seshka/Mac` is the app and what only a Mac has, `Sources/Seshka/Linux` is the
command, the service and reading `/proc`; everything else is shared.

## License

MIT. Copyright (c) 2026 JigJoy. See [LICENSE](LICENSE).

---

Built by the [JigJoy](https://jigjoy.ai) team · Issues: [github.com/jigjoy-ai/seshka/issues](https://github.com/jigjoy-ai/seshka/issues) · X: [@lotus_sbc](https://x.com/lotus_sbc)
