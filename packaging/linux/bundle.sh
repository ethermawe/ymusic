#!/usr/bin/env bash
# Run from the repository root. Use "appimage" on non-Debian build hosts.
set -euo pipefail
umask 022
[[ $(uname -m) == x86_64 ]]
build=${BUILD_DIR:-build-qt}
out=${OUT_DIR:-"$build/packages"}
mkdir -p "$out"
out=$(realpath "$out")
version=$(sed -n 's/^YMUSIC_VERSION:STRING=v*//p' "$build/CMakeCache.txt")
[[ $version =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]
qtpaths=${QTPATHS:-$(command -v qtpaths6 || command -v qtpaths || echo /usr/lib/qt6/bin/qtpaths)}
if [[ ! -x $qtpaths ]]; then qtpaths=$(command -v qtpaths6 || command -v qtpaths); fi
qml=$("$qtpaths" --query QT_INSTALL_QML)
plugins=$("$qtpaths" --query QT_INSTALL_PLUGINS)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
app=$tmp/AppDir
prefix=$(sed -n 's/^CMAKE_INSTALL_PREFIX:PATH=//p' "$build/CMakeCache.txt")
DESTDIR="$tmp/stage" cmake --install "$build"
mkdir -p "$app"
mv "$tmp/stage$prefix" "$app/usr"
lib=$app/usr/lib
mkdir -p "$lib"/qt6/{qml,plugins}
cp "$app/usr/share/applications/ymusic.desktop" "$app/"
cp "$app/usr/share/pixmaps/ymusic.png" "$app/"
ln -s ymusic.png "$app/.DirIcon"
cat >"$app/AppRun" <<'RUN'
#!/bin/sh
dir=$(dirname "$(readlink -f "$0")")
unset QT_PLUGIN_PATH QML_IMPORT_PATH QML2_IMPORT_PATH
export LD_LIBRARY_PATH="$dir/usr/lib:$dir/usr/lib/ymusic${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
exec "$dir/usr/bin/ymusic-qml" "$@"
RUN
chmod 755 "$app/AppRun"
printf '[Paths]\nPrefix=..\nPlugins=lib/qt6/plugins\nQmlImports=lib/qt6/qml\n' >"$app/usr/bin/qt.conf"
for module in QML QtCore QtQml QtQml/{Models,WorkerScript} QtQuick QtQuick/{Controls,Controls/Basic,Controls/Basic/impl,Controls/impl,Dialogs,Dialogs/quickimpl,Effects,Layouts,Shapes,Templates,Window} Qt/labs/{folderlistmodel,platform}; do
    [[ -d "$qml/$module" ]] || continue
    dest="$lib/qt6/qml/$module"
    mkdir -p "$dest"
    find "$qml/$module" -maxdepth 1 -type f ! -name '*.qmltypes' -exec cp -t "$dest" {} +
    if [[ -d "$qml/$module/qml" ]]; then cp -r "$qml/$module/qml" "$dest/"; fi
done
for group in tls wayland-decoration-client wayland-shell-integration wayland-graphics-integration-client xcbglintegrations; do
    if [[ -d "$plugins/$group" ]]; then cp -r "$plugins/$group" "$lib/qt6/plugins/"; fi
done
for plugin in platforms/libq{xcb,offscreen,wayland*}.so imageformats/libq{jpeg,gif,svg,webp}.so iconengines/libqsvgicon.so; do
    for file in "$plugins"/$plugin; do
        [[ -f $file ]] || continue
        install -Dm755 "$file" "$lib/qt6/plugins/${file#"$plugins"/}"
    done
done
test -f "$lib/qt6/plugins/platforms/libqxcb.so"
find "$app/usr" -type f \( -name '*.so' -o -name ymusic-qml \) -exec ldd {} + >"$tmp/deps"
if grep 'not found' "$tmp/deps"; then exit 1; fi
# Keep Qt private. Graphics drivers, glibc and audio services belong to the host.
awk '$2=="=>" && $1 ~ /^lib(Qt6|icu|double-conversion|b2|md4c|proxy|pcre2-16|xcb-|xkbcommon-x11|webp|sharpyuv)/ {print $1,$3}' "$tmp/deps" | sort -u |
while read -r name path; do cp -L "$path" "$lib/$name"; done
chmod -R a+rX "$app"
install -Dm644 LICENSE "$app/usr/share/doc/ymusic/copyright"
runtime=${APPIMAGE_RUNTIME:-"$tmp/runtime"}
if [[ ! -f "$runtime" ]]; then
    curl -fsSL --retry 3 https://github.com/AppImage/type2-runtime/releases/download/continuous/runtime-x86_64 -o "$runtime"
fi
echo "617aa77314d57c8b8e4fae9c3f0b35af7b30d5529cb69e98f64f92510ed98a46  $runtime" | sha256sum -c -
image="ymusic-$version-x86_64.AppImage"
mksquashfs "$app" "$tmp/fs" -noappend -all-root -comp zstd -no-progress -processors 4
cat "$runtime" "$tmp/fs" >"$out/$image"
chmod 755 "$out/$image"
(cd "$out" && sha256sum "$image" >"$image.sha256")
if [[ ${1:-all} == appimage ]]; then exit 0; fi

deb="$tmp/deb"
mkdir -p "$deb"/{DEBIAN,opt,usr/bin,usr/share}
cp -r "$app/usr/share/"{applications,icons,doc} "$deb/usr/share/"
mv "$app" "$deb/opt/ymusic"
for exe in ymusic ymusic-qml; do ln -s /opt/ymusic/AppRun "$deb/usr/bin/$exe"; done
cat >"$deb/DEBIAN/control" <<CONTROL
Package: ymusic
Version: $version
Section: sound
Priority: optional
Architecture: amd64
Maintainer: ethermawe <ethermawe@users.noreply.github.com>
Installed-Size: $(du -sk "$deb/opt" | cut -f1)
Depends: libc6 (>= 2.39), libstdc++6, libasound2t64, libgl1, libegl1, libopengl0, libxkbcommon0, libxcb1, libx11-6, libx11-xcb1, libxext6, libxrender1, libxfixes3, libxrandr2, libxcursor1, libxkbcommon-x11-0, libxcb-cursor0, libxkbfile1, libxi6, libsm6, libice6, libfontconfig1, libfreetype6, libglib2.0-0t64, libdbus-1-3, libwayland-client0, libwayland-cursor0, libwayland-egl1, libssl3t64, libgssapi-krb5-2, libwayland-server0, libvulkan1, libdrm2, zlib1g, ca-certificates
Recommends: xdg-utils
Homepage: https://github.com/ethermawe/ymusic
Description: Native Yandex Music desktop client
 Unofficial Qt Quick music player with a Rust audio engine.
CONTROL
pkg="ymusic_${version}_amd64.deb"
dpkg-deb --root-owner-group --build "$deb" "$out/$pkg"
(cd "$out" && sha256sum "$pkg" >"$pkg.sha256")
