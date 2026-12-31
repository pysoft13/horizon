#!/bin/bash
# Construit l'application sans le Qt 6 de l'image Clickable : en 24.04-1.x, le moteur web
# d'Ubuntu ne s'y installe pas. Les paquets officiels d'Ubuntu 24.04 sont téléchargés à part
# et dépaquetés dans le dossier de construction, sans rien installer dans l'image.
set -e
: "${ROOT:?}" "${BUILD_DIR:?}" "${INSTALL_DIR:?}" "${ARCH:?}" "${ARCH_TRIPLET:?}"

PAQUETS="qt6-base-dev qt6-declarative-dev qt6-webengine-dev libqt6webenginecore6-bin
qt6-wayland qt6-virtualkeyboard-plugin libqt6svg6
qml6-module-qtquick qml6-module-qtquick-window qml6-module-qtquick-layouts
qml6-module-qtqml-workerscript qml6-module-qt-labs-folderlistmodel
qml6-module-qtquick-virtualkeyboard qml6-module-qtwebengine libnss3
qml6-module-qtwebengine-controlsdelegates qml6-module-qtquick-dialogs
qml6-module-qtquick-controls qml6-module-qtquick-templates qml6-module-qt-labs-settings
fonts-noto-color-emoji"

case $ARCH in
    amd64) MIROIR=http://archive.ubuntu.com/ubuntu ;;
    *)     MIROIR=http://ports.ubuntu.com/ubuntu-ports ;;
esac

APT=$BUILD_DIR/apt
S=$BUILD_DIR/sysroot

# 1. Télécharger et dépaqueter Qt 6 (une seule fois)
if [ "$(cat "$S/.complet" 2>/dev/null)" != "$PAQUETS" ]; then
    mkdir -p "$APT/etc/apt.conf.d" "$APT/etc/preferences.d" "$APT/state/lists/partial" "$APT/cache/archives/partial" "$S"
    : > "$APT/state/status"
    for suite in noble noble-updates noble-security; do
        echo "deb [arch=$ARCH signed-by=/usr/share/keyrings/ubuntu-archive-keyring.gpg] $MIROIR $suite main universe"
    done > "$APT/etc/sources.list"
    # Configuration apt isolée : les dépôts et priorités de l'image ne sont pas lus
    cat > "$APT/apt.conf" <<CONF
Dir::Etc "$APT/etc";
Dir::State "$APT/state";
Dir::State::status "$APT/state/status";
Dir::Cache "$APT/cache";
APT::Architecture "$ARCH";
APT::Architectures { "$ARCH"; };
APT::Install-Recommends "false";
Debug::NoLocking "true";
CONF
    echo "[1/3] Téléchargement de Qt 6 (quelques centaines de Mo la première fois)"
    APT_CONFIG=$APT/apt.conf apt-get update --error-on=any
    APT_CONFIG=$APT/apt.conf apt-get install -y --download-only $PAQUETS
    echo "[2/3] Dépaquetage"
    for deb in "$APT"/cache/archives/*.deb; do
        dpkg-deb -x "$deb" "$S"
    done
    printf '%s' "$PAQUETS" > "$S/.complet"
fi

# 2. Compiler et assembler
echo "[3/3] Compilation et assemblage"
L=$S/usr/lib/$ARCH_TRIPLET
I=$S/usr/include/$ARCH_TRIPLET/qt6
BIN=$INSTALL_DIR/lib/$ARCH_TRIPLET/bin
mkdir -p "$BIN" "$INSTALL_DIR/qml" "$INSTALL_DIR/polices"

"$ARCH_TRIPLET-g++" -std=c++17 -O2 -fPIC \
    -isystem "$I" -isystem "$I/QtCore" -isystem "$I/QtGui" -isystem "$I/QtNetwork" \
    -isystem "$I/QtQml" -isystem "$I/QtQmlIntegration" -isystem "$I/QtQuick" \
    -isystem "$I/QtWebEngineCore" -isystem "$I/QtWebEngineQuick" \
    "$ROOT/src/main.cpp" -o "$BIN/horizon" \
    "$L/libQt6WebEngineQuick.so.6" "$L/libQt6Qml.so.6" "$L/libQt6Gui.so.6" "$L/libQt6Core.so.6" -ldl \
    -Wl,-rpath-link,"$L" -Wl,-rpath-link,"$S/lib/$ARCH_TRIPLET" -Wl,--allow-shlib-undefined

"$ARCH_TRIPLET-g++" -std=c++17 -O2 "$ROOT/src/lancer.cpp" -o "$BIN/horizon-lancer"
# Sans ces fichiers (repères de sélection, menus, dialogues des pages), l'appli plante au premier appui
for f in TouchHandle TouchSelectionMenu Menu AlertDialog; do
    test -f "$S/usr/lib/$ARCH_TRIPLET/qt6/qml/QtWebEngine/ControlsDelegates/$f.qml" || { echo "manquant : $f.qml" >&2; exit 1; }
done
cp -r "$ROOT/qml/." "$INSTALL_DIR/qml/"
cp "$S/usr/share/fonts/truetype/noto/NotoColorEmoji.ttf" "$INSTALL_DIR/polices/"
python3 "$ROOT/bundle.py" "$INSTALL_DIR" "$ARCH_TRIPLET" "$S"
