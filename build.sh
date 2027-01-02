#!/usr/bin/env bash
# Build the single-file installer. Players never need this script.
set -euo pipefail
cd "$(dirname "$0")"
# shellcheck source=versions.env
. ./versions.env

usage() {
    echo "Usage: ./build.sh [--no-game]"
    echo "  --no-game  leave the game out; the installer then downloads it from MSP"
}
with_game=1
case ${1:-} in
    '') ;; --no-game) with_game=0 ;; -h|--help) usage; exit ;; *) usage >&2; exit 1 ;;
esac

engine=$(command -v podman || command -v docker) || { echo "building needs podman or docker" >&2; exit 1; }
cache=build/cache
stage=build/stage
mkdir -p "$cache" dist

get() { # get FILE URL SHA256
    local file=$cache/$1
    [ -f "$file" ] || { echo "Downloading $1"; curl -fL --progress-bar -o "$file.part" "$2"; mv "$file.part" "$file"; }
    echo "$3  $file" | sha256sum -c --quiet
}
get wine.tar.xz "$WINE_URL" "$WINE_SHA256"
get mono.tar.xz "$MONO_URL" "$MONO_SHA256"
get innoextract.tar.xz "$INNOEXTRACT_URL" "$INNOEXTRACT_SHA256"
if [ "$with_game" = 1 ]; then
    setup=MovieStarPlanetSetup$GAME_VERSION.exe
    if [ -f "$setup" ] && [ ! -f "$cache/$setup" ]; then cp "$setup" "$cache/"; fi
    get "$setup" "$GAME_URL" "$GAME_SHA256"
fi

libs=$cache/libs-$(cat src/collect-libs.sh versions.env | sha256sum | cut -c1-12)
if [ ! -d "$libs" ]; then
    echo "Collecting fallback libraries from $LIBS_IMAGE"
    rm -rf "$libs.part"; mkdir -p "$libs.part"
    "$engine" run --rm -e LIBS_SNAPSHOT="$LIBS_SNAPSHOT" --security-opt label=disable \
        -v "$PWD/src/collect-libs.sh:/collect.sh:ro" -v "$PWD/$libs.part:/out" \
        "$LIBS_IMAGE" sh /collect.sh
    mv "$libs.part" "$libs"
fi

echo "Assembling"
rm -rf "$stage"
mkdir -p "$stage"/{bin,wine,lib}
tar -xf "$cache/wine.tar.xz" -C "$stage/wine" --strip-components=1
# Development files are not needed to run anything.
rm -rf "$stage"/wine/{include,share/man,share/applications}
find "$stage/wine" -name '*.a' -delete
(cd "$stage/wine/bin" && rm -f function_grep.pl widl winebuild winecpp winedump wineg++ winegcc winemaker wmc wrc)
mkdir -p "$stage/wine/share/wine/mono"
tar -xf "$cache/mono.tar.xz" -C "$stage/wine/share/wine/mono"
echo "Wine $WINE_VERSION with Mono $MONO_VERSION" > "$stage/wine-version"

mkdir -p build/inno
tar -xf "$cache/innoextract.tar.xz" -C build/inno --strip-components=1
install -m755 build/inno/bin/amd64/innoextract "$stage/bin/innoextract"
install -m755 "$libs/busybox" "$stage/bin/busybox"
install -m755 "$libs/xprop" "$stage/bin/xprop"
install -m755 src/msp "$stage/bin/msp"
cp "$libs"/lib/* "$stage/lib/"
name=MovieStarPlanet-linux-x86_64
if [ "$with_game" = 1 ]; then
    rm -rf build/game
    "$stage/bin/innoextract" -s -d build/game "$cache/$setup"
    mv build/game/app "$stage/game"
    echo "$GAME_VERSION" > "$stage/game/.msp-version"
else
    name+=-nogame
fi

echo "Compressing"
# CRC32 and no BCJ filter: busybox unxz supports nothing fancier.
tar -C "$stage" --owner=0 --group=0 --sort=name -cf - . | xz -T0 -"${XZ_LEVEL:-9}" --check=crc32 > build/payload.tar.xz

needed_kb=$(( $(du -sk "$stage" | cut -f1) + 900000 ))   # plus the Wine prefix
busybox_size=$(stat -c %s "$stage/bin/busybox")
sha=$(sha256sum build/payload.tar.xz | cut -d' ' -f1)
sed -e "s/@BUSYBOX_SIZE@/$busybox_size/" -e "s/@PAYLOAD_SHA256@/$sha/" \
    -e "s/@NEEDED_KB@/$needed_kb/" src/installer.sh > build/header
# The header contains its own size, so write it with a fixed width.
size=$(( $(stat -c %s build/header) - 13 + 6 ))
sed -i "s/@HEADER_SIZE@/$(printf '%-6s' "$size")/" build/header
[ "$(stat -c %s build/header)" = "$size" ] || { echo "header size mismatch" >&2; exit 1; }
out=dist/$name.run
rm -f "$out.sha256"          # never leave an old checksum next to a new file
cat build/header "$stage/bin/busybox" build/payload.tar.xz > "$out"
chmod +x "$out"
(cd dist && sha256sum "$name.run" > "$name.run.sha256")
ls -lh "$out"
