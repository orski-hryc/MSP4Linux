#!/bin/sh
# MovieStarPlanet for Linux: self-contained installer. Run it with: sh FILE
# The lines after the script are binary data: a static busybox, then the payload.
set -eu

header_size=@HEADER_SIZE@
busybox_size=@BUSYBOX_SIZE@
payload_sha256=@PAYLOAD_SHA256@
needed_kb=@NEEDED_KB@

home=${MSP_HOME:-${XDG_DATA_HOME:-$HOME/.local/share}/msp}
share_dir=${XDG_DATA_HOME:-$HOME/.local/share}
bin_dir=${MSP_BIN_DIR:-$HOME/.local/bin}

say() { printf '%s\n' "$*"; }
die() { printf 'Installation failed: %s\n' "$*" >&2; exit 1; }

case ${1:-} in
    '') ;;
    -h|--help)
        say "Usage: sh $0"
        say "Installs MovieStarPlanet for the current user into $home"
        say "and the command 'msp' into $bin_dir. Run it again to upgrade or repair."
        exit ;;
    *) die "unknown option '$1' (try --help)." ;;
esac

case $home in /*) ;; *) die "the install folder must be an absolute path." ;; esac
[ "$(uname -s)-$(uname -m)" = Linux-x86_64 ] || die "this needs 64-bit Intel/AMD Linux."
[ -e /lib64/ld-linux-x86-64.so.2 ] ||
    die "this needs a glibc-based distro. Alpine and other musl systems do not work, NixOS needs nix-ld."

mkdir -p "$home" "$bin_dir" "$share_dir/applications" "$share_dir/icons/hicolor/512x512/apps"
# Fields from the end of the df line: free, used %, mount point.
free_kb=$(df -Pk "$home" | sed -n '2s/.* \([0-9][0-9]*\)  *[0-9-]*%* .*/\1/p')
[ "${free_kb:-$needed_kb}" -ge "$needed_kb" ] || die "not enough disk space, $((needed_kb / 1024)) MB needed in $home."

new=$home/app.new
rm -rf "$new"
mkdir -p "$new"
trap 'rm -rf "$new"' EXIT
trap 'exit 130' INT TERM

bb=$new/busybox
tail -c +$((header_size + 1)) "$0" | head -c "$busybox_size" > "$bb"
chmod +x "$bb"
payload() { tail -c +$((header_size + busybox_size + 1)) "$0"; }

say "Checking the file..."
[ "$(payload | "$bb" sha256sum | cut -d' ' -f1)" = "$payload_sha256" ] ||
    die "the file is damaged or incomplete, please download it again."
say "Unpacking (this can take a minute)..."
payload | "$bb" unxz -c | "$bb" tar -x -C "$new" -f - || die "cannot unpack."
rm "$bb"

# Keep a newer game client that 'msp --update' fetched, and the whole prefix.
if [ -x "$home/app/bin/msp" ]; then
    "$home/app/bin/msp" --stop || :
    old_game=$(cat "$home/app/game/.msp-version" 2>/dev/null || echo 0)
    new_game=$(cat "$new/game/.msp-version" 2>/dev/null || echo 0)
    if [ "$old_game" != "$new_game" ] &&
        [ "$(printf '%s\n%s\n' "$old_game" "$new_game" | sort -V | tail -n 1)" = "$old_game" ]; then
        rm -rf "$new/game"
        mv "$home/app/game" "$new/game"
    fi
fi
rm -rf "$home/app"
mv "$new" "$home/app"
msp=$home/app/bin/msp

[ -f "$home/app/game/MovieStarPlanet.exe" ] || "$msp" --update
"$msp" --prepare

if [ -e "$bin_dir/msp" ] && [ ! -L "$bin_dir/msp" ]; then
    die "$bin_dir/msp exists and is not ours. Move it away and run this again."
fi
ln -sfn "$msp" "$bin_dir/msp"
cp "$home/app/game/icons/icon_512.png" "$share_dir/icons/hicolor/512x512/apps/moviestarplanet.png"
# An icon cache older than this folder is ignored. Without this, a cache left by
# another program hides the new icon.
touch "$share_dir/icons/hicolor"
cat > "$share_dir/applications/moviestarplanet.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=MovieStarPlanet
Exec="$msp"
Icon=moviestarplanet
Categories=Game;
StartupWMClass=moviestarplanet.exe
EOF

say ""
say "Done! Start the game from your app menu, or with the command: msp"
case :$PATH: in
    *:"$bin_dir":*) ;;
    *) say "The command works after you log in again. If not, add $bin_dir to your PATH." ;;
esac
exit 0
