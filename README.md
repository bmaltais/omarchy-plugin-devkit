# omarchy-plugin-devkit

Test and record an [Omarchy](https://omarchy.org) shell plugin, or a standalone Wayland app, in a **second desktop that your mouse and keyboard cannot drive**, with a guard that keeps a click inside it from acting on your machine. A standalone app (`DEVKIT_APP_CMD`) runs by default on the **headless backend**: a sway with no window, monitor, focus or seat on your desktop, so nothing the session does is an event of your compositor and your pointer never moves. A plugin needs the Omarchy shell, so it runs in a nested Hyprland that is a window of yours, and starting and ending it still opens a window and moves your cursor once (see [how it works](docs/how-it-works.md#what-a-host-window-cannot-avoid)).

- **`dev`**: start a nested Hyprland and Omarchy shell running your plugin from your checkout (or, in **app mode**, your standalone Wayland app's own command in a headless sway), then drive it: click, right-click, drag, scroll, hover, type, screenshot, read what the plugin logged, reload after an edit. Nothing of yours is restarted or changed (a plugin's nested Hyprland excepted: the cursor warp when the session ends). `dev selfcheck` proves the headless backend leaves your Hyprland alone.
- **`tour`**: record a short animation (AVIF or GIF) of the plugin being used, with captions and a human-looking pointer, for a README or a marketplace page. The same session, filmed.
- **`sheet`**: turn a recording into one contact sheet image, so you can check the whole of it at once.
- **`reload`**: put your checkout in your REAL shell (a link, a copy or a git clone, whichever the plugin is installed as), restart it, open a window, and report what the plugin logged. For after `dev`.
- **`pointer`**: click, hover and screenshot by the pixels of a screenshot, with your real pointer. For the live shell; `dev click` is the nested session's.
- **`check`**: one command for the pre-commit hook: shell scripts (bash -n, shellcheck), `lint`, `qmllint`, the manifest, and the app's own steps.
- **`qmllint`**: fail on any QML warning the app's baseline does not list (qmllint cannot see the shell's types, so hundreds are standing noise; a new one is a misspelt name).
- **`pre-commit`**: the git hook: refuse a commit on `main`, run `check`. `bin/pre-commit --install` writes `.githooks/pre-commit` and points git at it.
- **`try-setting`**: try a setting on your real shell, run a command, put your `shell.json` back.
- **`spare`**, **`hypr-events`**, **`release-branch`**: a throwaway window to test Hyprland calls on; a timestamped log of focus and window events; the open `release/<version>` branch.
- **`.github/workflows/app-check.yml`**: a reusable GitHub workflow that runs `check` for an app (`uses: …/app-check.yml@v0.4.1`).
- **`lint`**: project rules for the scripts that drive it, each one a mistake that cost a session.

It came out of three Omarchy plugins ([StartBar](https://github.com/bmaltais/StartBar), [StartDrive](https://github.com/bmaltais/StartDrive), [StartAppImage](https://github.com/bmaltais/StartAppImage)), which each had a copy and were tired of restarting their own shell, taking over their own pointer and filming a screen that had their windows on it.

```
you ── dev up ──► a nested Hyprland (a window of yours, parked on a virtual monitor 20,000 px to the right)
                    └─ quickshell: the Omarchy shell + your plugin, linked from your checkout
                    └─ a home of its own, and a guard in front of PATH
you ── dev click / type / shot / ipc ... ──► the session's own Wayland socket (a virtual pointer, wtype, grim)
you ── tour tours/hero.sh ──► the same session, filmed, with captions ──► screenshots/hero.avif
```

## Why it is safe to click in it

The nested session shares your user's systemd, your login session and your system bus. A plugin with a Shut down, Sleep, Lock or Sign out button would, when clicked in the session, run the real command. So the session runs with a **guard** first on its `PATH`: a stand-in for each of those commands (`omarchy-system*`, `poweroff`, `reboot`, `shutdown`, `hyprlock`, `uwsm`, and the power verbs of `systemctl` and `loginctl`) that refuses and writes the attempt to a log. The session is not started unless a login shell finds the guard first, and a probe proves it refuses, without ever passing a command to the real tool. `tests/guard.test.sh` holds it to that. Your pointer and keyboard are switched off inside the session, and the session's window is never put under your pointer.

## Use it

1. Add the kit to your plugin's repository as a **submodule** (`git submodule add <url> scripts/devkit`, then check out a tag): development tooling does not ship to users who install the plugin, and a marketplace review sees the plugin, not the kit ([docs/adopting.md](docs/adopting.md)). Or clone it beside the plugin.
2. Add a `devkit.conf` at the root of your plugin: at least its id.

   ```bash
   TOUR_PLUGIN_ID=io.example.hello
   TOUR_PLUGIN_WIDGET=0          # a service, not a bar widget
   DEVKIT_LAYERS=(omarchy-hello) # the layer-shell name of your window, so keys go only where it is up
   ```

3. Run it:

   ```sh
   export DEVKIT_APP_ROOT=$PWD          # or run it from the plugin's checkout, or add a two-line wrapper (docs/adopting.md)
   scripts/devkit/bin/dev up            # a session, and a view-only window of it on your screen
   scripts/devkit/bin/dev ipc io.example.hello open
   scripts/devkit/bin/dev shot /tmp/a.png
   scripts/devkit/bin/dev errors        # 0 = the plugin logged nothing
   scripts/devkit/bin/dev down
   ```

`examples/hello` is a complete small plugin with a `devkit.conf`, wrappers and a tour: `cd examples/hello && ./dev up && ./dev open && ./tour tours/hello.sh`.

**A standalone app instead of a plugin** (a Qt Quick binary, a terminal, anything that opens a Wayland window): replace `TOUR_PLUGIN_ID` with the command to run, and the same `dev` and `tour` drive it.

```bash
DEVKIT_APP_CMD=(build/myapp)    # run in the session instead of the Omarchy shell
DEVKIT_APP_CLASS=myapp          # the window's class, so the kit knows when it is up
```

`examples/standalone-app` is a runnable one (a terminal as the app): `cd examples/standalone-app && ./dev up && ./dev shot /tmp/a.png`. See [configuration.md](docs/configuration.md#standalone-app).

## Needs

Hyprland (the 0.56 Lua API: `hl.dsp.*`, `hl.monitor`, `hl.device`) on Omarchy, run from inside your Hyprland session. `hyprctl`, `jq`, `grim`, `wtype`, `quickshell`, `dbus-run-session`, `perl`; and for the pointer client, built on first use: `gcc`, `wayland-scanner`, `pkg-config` with `wayland-client` (Arch: `wayland`, `wayland-protocols`, `gcc`). `reload` also needs `omarchy-shell` and `journalctl`; `pointer` needs `ydotool` and a writable `/dev/uinput`; `qmllint` needs `qt6-declarative`. For `tour` and `sheet`: `ffmpeg` (with `drawtext`, and `libaom-av1` for AVIF), ImageMagick, `notify-send`. Each command checks and says what is missing.

## Documents

- [docs/configuration.md](docs/configuration.md): every variable and hook of `devkit.conf`, and what a tour file sets.
- [docs/testing.md](docs/testing.md): the test session, its commands, and how a plugin's own scripts (smoke tests, screenshots) use it.
- [docs/recording-tours.md](docs/recording-tours.md): writing and recording tours.
- [docs/ui-standards.md](docs/ui-standards.md): how the Start apps' windows, settings window and controls look and behave, and why; the part every app shares.
- [docs/how-it-works.md](docs/how-it-works.md): the design, and what went wrong on the way to it.
- [docs/adopting.md](docs/adopting.md): moving a plugin onto the kit, and what changed against the copies the three Start apps carry.

## Limits

One session at a time on the hyprland backend (the headless one has one per checkout, or per `DEV_SESSION`), one monitor, Hyprland only (a different Hyprland Lua API will need changes in `lib/session.sh`), and an Omarchy shell is assumed in plugin mode (`omarchy-shell`, its config layout); app mode needs none.

## Status

0.2.6: test-session cleanup: a `dev up` that fails half way undoes itself, the time-limit watcher ends with its session instead of outliving `dev down` and ending a later one, and the compositor exit is never sent without the session's signature. 0.2.5: the nested window is floated before it is resized, so the recorder gets the session size it asked for on a tiled workspace (the resize is repeated until Hyprland has applied it), and its video pass trims odd sides. 0.2.4: docs only: ui-standards.md names the reference design and implementation and says where StartBar's settings window differs on purpose (no scrim, size, no first run). 0.2.2: adds docs/ui-standards.md, the UI standards every Start app shares. 0.2.1: `reload` no longer reports an app with a scripts/devkit submodule folder as out of sync in copy mode. 0.2.0: adds `reload`, `pointer`, `check`, `qmllint`, `pre-commit`, `try-setting`, `release-branch`, `spare`, `hypr-events` and a reusable `app-check` workflow, the scripts the three Start apps each carried. 0.1.x: the test session, recorder and guard, extracted from StartBar's copy; StartBar is on it, StartDrive and StartAppImage are next (docs/adopting.md).
0.2.7: the ledger — a session writes down each thing it creates (far monitor, sandbox folder, nested compositor folder and socket) as it makes it, and `dev`/`tour` undo the list on every way out, including the next run after a crash; `DEV_WINDOW=1 dev up` keeps the session window on your screen; `qmllint` lists a warning with no id as `other` instead of crashing.
0.2.8: the check runs in an Arch container with qmllint and quickshell installed, so the qmllint baseline made on an Omarchy machine holds in CI (Ubuntu's older Qt reported every baselined warning as new).
0.2.9: the test session asks for its window size for six seconds (not two) and accepts one pixel over, so a window that maps late no longer comes out too small for the recorder to crop.
0.3.0: app mode: `DEVKIT_APP_CMD` in `devkit.conf` runs a standalone Wayland app (a Qt Quick app, say) in the session instead of the Omarchy shell and plugin; `dev` and `tour` drive it unchanged (docs/configuration.md#standalone-app).

0.3.1: tests can never touch real input (a tripwire on `PATH`, a `ydotoold` count, `bin/pointer` refuses under `DEVKIT_NO_REAL_INPUT=1`); the session window is floated with `action = "on"` (`"set"` toggled and tiled it: the 819x492 bug), `dev up` fails unless the window and the nested monitor have the asked size, and `bin/lint` flags `action = "set"`; fewer cursor warps (a silent move, no focus hand-back, no view window unless `DEV_WATCH=1`); `vptr` and `wtype` refuse a socket that is not a nested compositor's; the docs no longer claim a host window is event-free.

0.4.0: the headless backend: an app (`DEVKIT_APP_CMD`) runs by default in a headless sway (`DEVKIT_BACKEND=headless`) with no window, monitor, focus or seat on your desktop, in a private runtime folder, in software GL for Qt; `dev` (status, shot, click, move, scroll, type, key, errors, reload, down) and `tour` work against it, with the guard, the sandbox and the ledger as before; `dev selfcheck` watches your Hyprland read-only while a session runs and fails on any window, monitor, focus or workspace event. A plugin keeps the nested Hyprland (`DEVKIT_BACKEND=hyprland`, the only choice for it).

0.4.1: `app-check` passes again with Qt 6.12.1: it adds the `export` line that Arch's quickshell, built with Qt 6.12.0, lacks in its `qmldir` files, without which `qmllint` could not import `Quickshell.Hyprland` or `Quickshell.I3`.

0.4.2: the session's sandbox cannot reach your real Omarchy state: `~/.local/state/omarchy/current` is a copy in the sandbox (it was a link to the real folder, so a conf that wrote there wrote to your theme), and absolute symlinks in the copied themes are pointed into the sandbox (docs/how-it-works.md#what-the-sandbox-shares-with-your-real-home); the session no longer inherits `QT_QPA_PLATFORMTHEME`, which crashed Quickshell with Omarchy's qtengine in a sandbox home that has none.

MIT licensed.
