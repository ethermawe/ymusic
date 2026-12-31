#!/usr/bin/env bash
# Run in a disposable Ubuntu container without the build toolchain or host Qt.
set -euo pipefail
cd /packages
sha256sum -c ./*.sha256
apt-get update -qq
DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ./*.deb
export LD_LIBRARY_PATH=/opt/ymusic/usr/lib:/opt/ymusic/usr/lib/ymusic
for binary in /opt/ymusic/usr/bin/ymusic-qml /opt/ymusic/usr/lib/qt6/plugins/platforms/*.so; do
    ldd "$binary" > /tmp/ymusic-deps
    if grep 'not found' /tmp/ymusic-deps; then exit 1; fi
done
unset LD_LIBRARY_PATH
bash /smoke.sh /usr/bin/ymusic
apt-get purge -y ymusic
bash /smoke.sh ./*.AppImage --appimage-extract-and-run
