#!/usr/bin/env bash
# Build, test and publish a GitHub release. Usage: ./release.sh VERSION [--dry-run]
# Only the --no-game file is published: the game client belongs to MSP.
set -euo pipefail
cd "$(dirname "$0")"

usage() {
    echo "Usage: ./release.sh VERSION [--dry-run]     for example: ./release.sh 1.0.0"
    echo "  --dry-run  build and test, but publish nothing"
}
die() { echo "release: $*" >&2; exit 1; }

version='' dry=0
for arg; do
    case $arg in
        -h|--help) usage; exit ;;
        --dry-run) dry=1 ;;
        -*) usage >&2; exit 1 ;;
        *) [ -z "$version" ] || { usage >&2; exit 1; }; version=${arg#v} ;;
    esac
done
[ -n "$version" ] || { usage >&2; exit 1; }
[[ $version =~ ^[0-9]+(\.[0-9]+){1,2}$ ]] || die "the version must look like 1.1 or 1.1.0, not '$version'."
tag=v$version
file=dist/MovieStarPlanet-linux-x86_64-nogame.run

# Find every problem before the slow part.
command -v Xvfb >/dev/null || die "the tests need Xvfb."
commit=$(git rev-parse HEAD)
if [ "$dry" = 0 ]; then
    command -v gh >/dev/null || die "needs the GitHub command line tool: https://cli.github.com"
    gh auth status >/dev/null 2>&1 || die "not logged in to GitHub, run: gh auth login"
    [ -z "$(git status --porcelain)" ] || die "there are uncommitted changes, commit them first."
    git fetch --quiet --tags origin
    [ "$commit" = "$(git rev-parse '@{upstream}')" ] || die "this commit is not what is on GitHub, push or pull first."
    ! git rev-parse -q --verify "refs/tags/$tag" >/dev/null || die "$tag already exists."
fi

./build.sh --no-game

echo "Testing (takes a few minutes)"
logs=build/release-logs
mkdir -p "$logs"
tests/launcher.sh > "$logs/launcher.log" 2>&1 & launcher=$!
tests/smoke.sh "$file" > "$logs/smoke.log" 2>&1 & smoke=$!
failed=''
wait "$launcher" || failed+=" launcher"
wait "$smoke" || failed+=" smoke"
for name in $failed; do echo "--- $name failed:"; tail -n 20 "$logs/$name.log"; done
[ -z "$failed" ] || die "tests failed, nothing was published. Logs: $logs"
echo "Tests passed"
(cd dist && sha256sum -c --quiet "${file##*/}.sha256") || die "the checksum does not match, nothing was published."

if [ "$dry" = 1 ]; then echo "Dry run: $file is ready, nothing was published."; exit; fi
[ "$(git rev-parse HEAD)" = "$commit" ] && [ -z "$(git status --porcelain)" ] ||
    die "the source changed during the build, nothing was published."

read -rp "Publish $tag to GitHub? [y/N] " answer || answer=''
case $answer in y|Y|yes) ;; *) echo "Nothing was published."; exit 1 ;; esac
gh release create "$tag" "$file" "$file.sha256" --target "$commit" \
    --title "MovieStarPlanet for Linux $version" --generate-notes
