# Warning

I don't know how this code works and I didn't read it. This is **lazy
vibeslop**.

# MovieStarPlanet for Linux

Play MovieStarPlanet on Linux from a single file.

## Install

```sh
sh MovieStarPlanet-linux-x86_64.run
```

Then start **MovieStarPlanet** from your app menu, or run:

```sh
msp
```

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
- any desktop distro with glibc 2.25 or newer
- about 4 GB of memory

Measure a running game with `tests/profile.py`. If it gets slower over time, run
`tests/profile.py --watch | tee slow.log` while you play to see what changes.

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

## Copyright

This is an unofficial project, not connected to MovieStarPlanet ApS.
The game client that is downloaded during installation belongs to
MovieStarPlanet ApS.

GPL license applies only to the code used to download and launch it.
