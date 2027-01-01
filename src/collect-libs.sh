#!/bin/sh
# Runs inside the LIBS_IMAGE container (see build.sh). Fills /out with the
# libraries Wine needs, their dependencies, and a static busybox.
set -eu
export DEBIAN_FRONTEND=noninteractive
# A fixed date keeps builds reproducible, and keeps working now that this
# Debian release has left the normal mirrors.
mirror=http://snapshot.debian.org/archive
cat > /etc/apt/sources.list <<EOF
deb [check-valid-until=no] $mirror/debian/$LIBS_SNAPSHOT bullseye main
deb [check-valid-until=no] $mirror/debian-security/$LIBS_SNAPSHOT bullseye-security main
EOF
echo 'Acquire::Retries "5";' > /etc/apt/apt.conf.d/80retries
apt-get update -qq -o APT::Update::Error-Mode=any
apt-get install -y -qq --no-install-recommends busybox-static \
    libx11-6 libxext6 libxrender1 libxrandr2 libxi6 libxcursor1 libxfixes3 \
    libxcomposite1 libxinerama1 libxxf86vm1 libfreetype6 libfontconfig1 \
    libgnutls30 libasound2 libpulse0 x11-utils >/dev/null

mkdir -p /out/lib
cp /bin/busybox /out/busybox
cp /usr/bin/xprop /out/xprop      # needs only libX11, which is collected below
for applet in awk mkfifo sha256sum tar unxz; do
    /out/busybox --list | grep -qx "$applet" || { echo "busybox lacks $applet" >&2; exit 1; }
done
for lib in libX11.so.6 libXext.so.6 libXrender.so.1 libXrandr.so.2 libXi.so.6 \
    libXcursor.so.1 libXfixes.so.3 libXcomposite.so.1 libXinerama.so.1 \
    libXxf86vm.so.1 libfreetype.so.6 libfontconfig.so.1 libgnutls.so.30 \
    libasound.so.2 libpulse.so.0; do
    path=$(ldconfig -p | awk -v l="$lib" '$1 == l { print $NF; exit }')
    [ -n "$path" ] || { echo "missing in image: $lib" >&2; exit 1; }
    echo "$path"
    ldd "$path" | awk '$2 == "=>" { print $3 }'
done | sort -u | while read -r path; do
    case ${path##*/} in
        # glibc must always be the one of the host.
        libc.so*|libm.so*|libdl.so*|libpthread.so*|librt.so*|libresolv.so*|libnsl.so*|libutil.so*) ;;
        *) cp -L "$path" /out/lib/ ;;
    esac
done
