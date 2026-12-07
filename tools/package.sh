#!/bin/sh
# Exporte Trois Voies pour macOS (.dmg universel), Windows (.exe) et Linux (x86_64) dans build/.
# Prérequis : Godot 4.7.2 et ses modèles d'export (Éditeur > Gérer les modèles d'export).
set -e
cd "$(dirname "$0")/.."
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
VERSION=$(sed -n 's/^config\/version="\(.*\)"/\1/p' project.godot)
rm -rf build && mkdir -p build/macos build/windows build/linux
"$GODOT" --headless --path . --import >/dev/null 2>&1 || true
"$GODOT" --headless --path . --export-release macOS "build/macos/Trois Voies.dmg"
"$GODOT" --headless --path . --export-release Windows build/windows/TroisVoies.exe
"$GODOT" --headless --path . --export-release Linux build/linux/TroisVoies.x86_64
cp assets/branding/icon_1024.png build/linux/TroisVoies.png
cat > build/linux/TroisVoies.desktop <<DESKTOP
[Desktop Entry]
Type=Application
Name=Trois Voies
Comment=MOBA médiéval en 3D
Exec=TroisVoies.x86_64
Icon=TroisVoies
Terminal=false
Categories=Game;StrategyGame;
DESKTOP
(cd build/windows && zip -q -9 "../TroisVoies-$VERSION-windows.zip" TroisVoies.exe)
(cd build/linux && tar -czf "../TroisVoies-$VERSION-linux.tar.gz" TroisVoies.x86_64 TroisVoies.png TroisVoies.desktop)
mv "build/macos/Trois Voies.dmg" "build/TroisVoies-$VERSION-macos.dmg"
ls -lh build/*.dmg build/*.zip build/*.tar.gz
