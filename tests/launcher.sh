#!/usr/bin/env bash
# Fast tests of src/msp against a fake Wine. Needs a static or system busybox.
set -euo pipefail
cd "$(dirname "$0")/.."
bb=
for f in build/cache/libs-*/busybox "$(command -v busybox || :)"; do [ ! -x "$f" ] || { bb=$f; break; }; done
[ -n "$bb" ] || { echo "needs busybox (or run build.sh first)"; exit 1; }
tmp=$(mktemp -d); trap 'rm -rf "$tmp"' EXIT
home="$tmp/m s p"; app=$home/app
mkdir -p "$app"/{bin,lib,game,wine/bin} "$home/prefix/drive_c/users/me"
cp src/msp "$app/bin/"; cp "$bb" "$app/bin/busybox"
echo W1 > "$app/wine-version"; echo W1 > "$home/prefix/.msp-wine"
echo 1.0 > "$app/game/.msp-version"; touch "$app/game/MovieStarPlanet.exe"
cat > "$app/wine/bin/wine" <<'F'
#!/bin/sh
if [ "$1" = reg ]; then echo "$*" >> "$T/reg"; exit; fi
echo "$*" >> "$T/calls"
n=$(wc -l < "$T/calls")
echo $$ > "$T/pid"
line() { echo "$1:err:sync:RtlpWaitForCriticalSection section 7733 \"?\" wait timed out in thread $1, blocked by $2, retrying (60 sec)" >&2; }
case $MODE in
    once) [ "$n" -gt 1 ] || { line 01dc 00d4; line 00d4 01dc; exec sleep 20; } ;;
    always) line 01dc 00d4; line 00d4 01dc; exec sleep 20 ;;
    harmless) line 01dc 00d4; line 00d4 0333; sleep 1 ;;
    fail) exit 7 ;;
esac
F
cat > "$app/wine/bin/wineserver" <<'F'
#!/bin/sh
[ ! -s "$T/pid" ] || kill "$(cat "$T/pid")" 2>/dev/null || :
rm -f "$T/pid"
F
cat > "$app/bin/xprop" <<'F'
#!/bin/sh
printf 'RESOURCE_MANAGER(STRING) = "Xcursor.size:\\t48\\nXft.dpi:\\t%s\\nXft.hinting:\\t1\\n"\n' "${DESKTOP_DPI:-96}"
F
chmod +x "$app"/wine/bin/* "$app/bin/xprop"
export T=$tmp DISPLAY=:0
check() { # check NAME MODE WANT_STATUS WANT_STARTS [ARGS...]
    local name=$1 want=$3 starts=$4 got=0; export MODE=$2; shift 4; : > "$tmp/calls"
    timeout 15 "$app/bin/msp" "$@" >/dev/null 2>&1 || got=$?
    [ "$got" = "$want" ] && [ "$(wc -l < "$tmp/calls")" = "$starts" ] ||
        { echo "FAIL - $name: status $got, $(wc -l < "$tmp/calls") starts"; exit 1; }
    echo "ok - $name"
}
check "normal run" none 0 1
check "exit status is passed on" fail 7 1
check "restarts after a deadlock" once 0 2
check "gives up after three deadlocks" always 1 3
check "a one-sided wait is not a deadlock" harmless 0 1
check "window size" none 0 1 --size 1024x700
grep -q '"width":1024,"height":700' "$home/prefix/drive_c/users/me/AppData/Roaming/MovieStarPlanet/window_state.json"
check "refuses a bad size" none 1 0 --size 12
check "refuses a missing size" none 1 0 --size
dpi() { # dpi NAME WANTED_CALLS WANTED_DPI [ARGS...]: what is written to the registry
    local name=$1 calls=$2 want=$3; shift 3; : > "$tmp/reg"
    check "$name" none 0 1 "$@"
    [ "$(wc -l < "$tmp/reg")" = "$calls" ] && [ "$(cat "$home/prefix/.msp-dpi" 2>/dev/null || echo 96)" = "$want" ] ||
        { echo "FAIL - $name: $(cat "$tmp/reg")"; exit 1; }
}
dpi "an unscaled desktop changes nothing" 0 96
export DESKTOP_DPI=192
dpi "follows the desktop scale" 1 192
dpi "the same scale is not written again" 0 192
dpi "scale by hand" 1 144 --scale 150
dpi "the scale is remembered" 0 144
dpi "back to automatic" 1 192 --scale auto
for bad in 50 1000 big ''; do check "refuses scale '$bad'" none 1 0 --scale "$bad"; done

MODE=harmless "$app/bin/msp" >/dev/null 2>&1 & sleep 0.3
lock=$(cat "$home/lock"); check "a second start leaves the first one alone" none 0 1
[ "$(cat "$home/lock")" = "$lock" ]; wait
if src/msp --uninstall -y 2>/dev/null; then echo "FAIL - runs outside an install"; exit 1; fi
echo "ok - refuses to run outside an install"
