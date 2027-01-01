#!/usr/bin/env bash
# Install the bundle on this computer into a temporary folder and try every
# option. Usage: tests/smoke.sh FILE.run [SCREENSHOT.png]
# Needs Xvfb. With a screenshot path it also needs ImageMagick.
set -euo pipefail
run=$(readlink -f "$1"); shot=${2:-}
tmp=$(mktemp -d "${TMPDIR:-/tmp}/msp test.XXXX")
export HOME="$tmp/home" MSP_BIN_DIR="$tmp/bin" XDG_DATA_HOME="$tmp/share dir"
mkdir -p "$HOME"
unset MSP_HOME WAYLAND_DISPLAY WINEPREFIX WINEDEBUG
exec 8<>"$tmp/display"; Xvfb -displayfd 8 -screen 0 1280x800x24 >/dev/null 2>&1 & x=$!
trap '"$MSP_BIN_DIR/msp" --stop 2>/dev/null || :; kill $x; rm -rf "$tmp"' EXIT
while [ ! -s "$tmp/display" ]; do sleep 0.1; done
DISPLAY=:$(tr -d '\n' < "$tmp/display"); export DISPLAY
ok() { echo "ok - $*"; }
fail() { echo "FAIL - $*"; exit 1; }

head -c 100000000 "$run" > "$tmp/cut.run"
if sh "$tmp/cut.run" > "$tmp/log" 2>&1; then fail "a cut-off file installs"; fi
grep -q 'damaged or incomplete' "$tmp/log" && [ ! -e "$MSP_BIN_DIR/msp" ] || fail "cut-off file: $(cat "$tmp/log")"
ok "a cut-off download is refused"
rm "$tmp/cut.run"

time sh "$run"
msp=$MSP_BIN_DIR/msp
"$msp" --version
"$msp" --doctor && ok doctor
for bad in "--nope" "--size" "--size 9x9"; do
    # shellcheck disable=SC2086
    if "$msp" $bad >/dev/null 2>&1; then fail "accepted: $bad"; fi
done
ok "bad options are refused"

start() { "$msp" --debug "$@" > "$tmp/game.log" 2>&1 & game=$!; }
wait_login() { # the game runs its login check in the embedded browser
    for _ in $(seq 60); do
        grep -q WAFChallengeLoaded "$tmp/game.log" && return
        kill -0 "$game" 2>/dev/null || break
        sleep 1
    done
    tail -n 30 "$tmp/game.log"; fail "login page not reached"
}
start; wait_login; sleep 6
[ -z "$shot" ] || import -window root "$shot"
ok "the game reaches the login page"
"$msp" --stop; wait "$game" || :
start --size 900x650; wait_login; sleep 6
[ -z "$shot" ] || import -window root "${shot%.png}-size.png"
"$msp" --stop; wait "$game" || :
grep -q '"height":650' "$XDG_DATA_HOME"/msp/prefix/drive_c/users/*/AppData/Roaming/MovieStarPlanet/window_state.json ||
    fail "the window size was not used"
ok "window size"

echo keep > "$XDG_DATA_HOME/msp/prefix/marker"
sh "$run" >/dev/null
[ -f "$XDG_DATA_HOME/msp/prefix/marker" ] || fail "reinstalling lost the saved data"
ok "reinstalling keeps saved data"
"$msp" --reset -y; [ ! -e "$XDG_DATA_HOME/msp/prefix" ] || fail reset
ok reset
"$msp" --uninstall -y
left=$(find "$XDG_DATA_HOME" "$MSP_BIN_DIR" ! -type d)
[ -z "$left" ] || fail "left behind: $left"
ok uninstall
