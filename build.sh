#!/bin/bash
# Monta dist/Claude Infinit.app e o .zip da release.
# uso: ./build.sh [versao]
set -euo pipefail
cd "$(dirname "$0")"

VERSAO="${1:-$(cat VERSION)}"
VERSAO="${VERSAO#v}"
APP="dist/Claude Infinit.app"

rm -rf dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

sed "s/__VERSION__/$VERSAO/g" src/Info.plist > "$APP/Contents/Info.plist"
cp src/launcher.sh "$APP/Contents/MacOS/claude-infinit"
chmod +x "$APP/Contents/MacOS/claude-infinit"
cp assets/icon.icns "$APP/Contents/Resources/icon.icns"

# limpa extended attributes, senao o codesign recusa o bundle
xattr -cr "$APP" 2>/dev/null || true

# assinatura ad-hoc: nao substitui notarizacao, mas evita o erro
# "app esta danificado" em algumas versoes do macOS.
codesign --force --sign - "$APP" || echo "aviso: codesign falhou, seguindo sem assinar"

( cd dist && ditto -c -k --sequesterRsrc --keepParent "Claude Infinit.app" "Claude-Infinit-$VERSAO.zip" )

echo "pronto:"
echo "  dist/Claude Infinit.app"
echo "  dist/Claude-Infinit-$VERSAO.zip"
