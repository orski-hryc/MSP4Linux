#!/usr/bin/env bash
# Install and start the game in bare containers of several distros.
# Usage: tests/distros.sh FILE.run OUTDIR [IMAGE...]
# --ipc=host: X11 shared memory does not work across containers otherwise.
# Needs podman or docker, Xvfb and ImageMagick. Screenshots and logs: OUTDIR.
set -euo pipefail
run=$(readlink -f "$1"); mkdir -p "$2"; out=$(readlink -f "$2"); shift 2
[ $# -gt 0 ] || set -- ubuntu:20.04 debian:12 fedora:44 archlinux:latest opensuse/tumbleweed:latest
engine=$(command -v podman || command -v docker)

cat > "$out/inside.sh" <<'I'
# Every desktop has root certificates, but the Debian and Ubuntu images do not.
if [ ! -e /etc/ssl/certs/ca-certificates.crt ] && command -v apt-get >/dev/null; then
    { apt-get update && apt-get install -y --no-install-recommends ca-certificates; } >/dev/null 2>&1
fi
sh /game.run || exit 1
msp=$HOME/.local/bin/msp
"$msp" --doctor || :
"$msp" --debug > /tmp/game.log 2>&1 &
i=0
while [ $i -lt 70 ]; do
    if grep -q WAFChallengeLoaded /tmp/game.log; then echo LOGIN-PAGE-REACHED; break; fi
    sleep 1; i=$((i + 1))
done
sleep 8; touch /out/ready; sleep 4
cp /tmp/game.log /out/game.log
"$msp" --stop
I

one() {
    local image=$1 dir=$out/${1//[:\/]/-} x cid d
    local repo=$image; [[ $repo == */* ]] || repo=library/$repo
    rm -rf "$dir"; mkdir -p "$dir"
    Xvfb -ac -displayfd 3 -screen 0 1280x800x24 3>"$dir/display" >/dev/null 2>&1 & x=$!
    while [ ! -s "$dir/display" ]; do sleep 0.2; done
    d=$(tr -d '\n' < "$dir/display")
    "$engine" run --rm --ipc=host --security-opt label=disable -e DISPLAY=":$d" -e HOME=/root \
        -v /tmp/.X11-unix:/tmp/.X11-unix:ro -v "$run:/game.run:ro" \
        -v "$out/inside.sh:/inside.sh:ro" -v "$dir:/out" \
        "docker.io/$repo" sh /inside.sh > "$dir/install.log" 2>&1 & cid=$!
    while kill -0 $cid 2>/dev/null && [ ! -e "$dir/ready" ]; do sleep 1; done
    DISPLAY=:$d import -window root "$dir/screen.png" || :
    wait $cid || :
    kill $x
    if grep -q LOGIN-PAGE-REACHED "$dir/install.log"; then echo "ok - $image"; else echo "FAIL - $image, see $dir"; return 1; fi
}
status=0; pids=()
for image in "$@"; do one "$image" & pids+=($!); done
for p in "${pids[@]}"; do wait "$p" || status=1; done
exit $status
