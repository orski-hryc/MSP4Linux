# Design

**Goal:** one downloaded file, run once, then `msp` works. The same on every
distro and every machine, without root or extra packages.

## Approaches

1. **Self-extracting file with a pinned portable Wine (chosen).** Needs only
   `sh` and basic tools. The unpacker is included.
2. AppImage. Also one file, but needs FUSE on the host, and still has to
   register the command and the menu entry.
3. Flatpak, Lutris, Bottles. The user must set up that tool first.
4. The distro's Wine. Each distro splits it differently. Fedora, for example,
   leaves out `mscms.dll`, which makes the game claim that Adobe AIR is missing.

## Decisions

- **wow64 Wine build:** runs the 32-bit game without 32-bit host libraries.
- **Mono is required.** The game shows its login page without it, but the hidden
  browser that runs the server's bot check does not load.
- **Host libraries first.** Bundled ones are linked only if the host lacks them.
  Graphics drivers must come from the host, and overriding the libraries they
  use could break them. Bundled ones come from Debian 11, old enough to run
  on newer systems.
- **Program and data are separate.** `app/` is replaced on upgrade, `prefix/`
  (logins, settings) survives.
- **Deadlock recovery.** Wine can deadlock during startup. The cause inside Wine
  was not found. `msp` reads Wine's lock messages and restarts the game when
  two threads wait for each other, up to three starts.
- **Scaling.** Wine draws at 96 dpi by default, so the game is tiny on scaled
  desktops. `msp` reads `Xft.dpi` at every start and passes it on. `--scale`
  overrides it.
