# === Human Created Content ===

I don't know how this code works and I didn't read it. This is **lazy
vibeslop**.

## Running

Download latest realease `*.run` file and

```bash
sh *.run
```

then you can start the game with

```bash
msp
```

# === End Human Created Content ===

# MovieStarPlanet for Linux

Play MovieStarPlanet on Linux from a single file. Nothing else to set up: no
Wine, no Lutris, no root password.

## Install

```sh
sh MovieStarPlanet-linux-x86_64.run
```

Then start **MovieStarPlanet** from your app menu, or run:

```sh
msp
```

To use it on another computer, copy the `.run` file there and do the same.
Run a newer `.run` file to upgrade. Your saved logins are kept.

## Options

| Command | What it does |
|---|---|
| `msp` | start the game |
| `msp --scale 150` | make text and everything else bigger (100 to 500, remembered) |
| `msp --scale auto` | follow the scaling of your desktop again (the default) |
| `msp --size 1280x800` | set the window size (the game keeps its proportions) |
| `msp --stop` | close the game if it hangs |
| `msp --update` | get the newest game client from moviestarplanet.com |
| `msp --doctor` | check this computer for problems |
| `msp --debug` | start and show Wine and game messages |
| `msp --reset` | forget logins and settings |
| `msp --uninstall` | remove everything |

## Requirements

- 64-bit Intel/AMD computer and about 2.5 GB of free disk space
- any desktop distro with glibc 2.25 or newer, so roughly anything since 2017
- at least 4 GB of memory with swap enabled, 8 GB is comfortable
- a graphical session (X11, or Wayland with XWayland, which is the default everywhere)

The game uses about 1.9 GB of memory and peaks at 2.4 GB while starting. More
than half of that is its embedded browser. Limited to 1.5 GB it still ran, with
850 MB moved to swap. Drawing takes most of one CPU core. These numbers are from
the login screen on an Intel i7-1265U, busy places in the game may need more.
Measure a running game with `tests/profile.py`.

Musl distros such as Alpine do not work. NixOS would need `nix-ld` (untested).
ARM computers do not work.

## What is inside

The file holds a portable build of Wine, Wine Mono (the game's embedded browser
needs .NET, and login depends on that browser), the official Windows client, and
common libraries. A bundled library is used only if your computer lacks it.

Everything is installed into `~/.local/share/msp`, plus the `msp` command in
`~/.local/bin` and a menu entry. Other Wine setups are not touched.

Wine sometimes freezes while the game starts (1 in about 50 starts in testing).
`msp` notices this and starts the game again by itself.

## Build it yourself

Needs `podman` or `docker`, `curl`, `tar` and `xz`.

```sh
./build.sh             # everything in one file
./build.sh --no-game   # without the game; the installer downloads it from MSP
```

The result is in `dist/`. All downloads are pinned by checksum in `versions.env`.

Test it with:

```sh
tests/launcher.sh                          # seconds, uses a fake Wine
tests/smoke.sh dist/FILE.run               # real install in a temporary folder
tests/distros.sh dist/FILE.run /tmp/out    # bare containers of five distros
```

## Sharing

The game client belongs to MovieStarPlanet ApS. The full file contains it, so do
not publish that one without their permission. Share the `--no-game` file instead.

This is an unofficial project, not connected to MovieStarPlanet ApS.
MovieStarPlanet 2 is not included, it runs in a normal browser.
