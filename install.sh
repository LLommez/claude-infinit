#!/bin/bash
# Instala o Claude Infinit em ~/Applications.
#
#   curl -fsSL https://raw.githubusercontent.com/LLommez/claude-infinit/main/install.sh | bash
#
# ou, dentro de um clone do repositorio:   ./install.sh
set -euo pipefail

REPO="${CLAUDE_INFINIT_REPO:-LLommez/claude-infinit}"
REF="${CLAUDE_INFINIT_REF:-main}"
DEST="${CLAUDE_INFINIT_DEST:-$HOME/Applications}"
APP="$DEST/Claude Infinit.app"
RAW="https://raw.githubusercontent.com/$REPO/$REF"

[ "$(uname -s)" = "Darwin" ] || { echo "erro: o Claude Infinit so' funciona no macOS." >&2; exit 1; }

# Roda a partir de um clone ou direto da internet?
ORIGEM="$(cd "$(dirname "${BASH_SOURCE[0]:-.}")" 2>/dev/null && pwd || echo .)"
if [ -f "$ORIGEM/src/launcher.sh" ]; then
  MODO="local ($ORIGEM)"
else
  MODO="download de $REPO@$REF"
  command -v curl >/dev/null || { echo "erro: curl nao encontrado." >&2; exit 1; }
fi

pegar() { # pegar <caminho-no-repo> <arquivo-destino>
  if [ -f "$ORIGEM/$1" ]; then
    cp "$ORIGEM/$1" "$2"
  else
    curl -fsSL "$RAW/$1" -o "$2" || { echo "erro: falha ao baixar $1" >&2; exit 1; }
  fi
}

echo "Claude Infinit - instalando ($MODO)"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT

VERSAO=dev
pegar VERSION "$TMP/VERSION" 2>/dev/null && VERSAO="$(tr -d ' \n' < "$TMP/VERSION")" || true

NOVO="$TMP/Claude Infinit.app"
mkdir -p "$NOVO/Contents/MacOS" "$NOVO/Contents/Resources"
pegar src/Info.plist      "$TMP/Info.plist"
pegar src/launcher.sh     "$NOVO/Contents/MacOS/claude-infinit"
pegar assets/icon.icns    "$NOVO/Contents/Resources/icon.icns"
sed "s/__VERSION__/$VERSAO/g" "$TMP/Info.plist" > "$NOVO/Contents/Info.plist"
chmod +x "$NOVO/Contents/MacOS/claude-infinit"
xattr -cr "$NOVO" 2>/dev/null || true
codesign --force --sign - "$NOVO" 2>/dev/null || true

mkdir -p "$DEST"
if [ -e "$APP" ]; then
  echo "  substituindo a versao anterior (suas instancias e logins nao sao tocados)"
  rm -rf "$APP"
fi
mv "$NOVO" "$APP"

# o app e' construido aqui, entao nao carrega quarentena do Gatekeeper
xattr -dr com.apple.quarantine "$APP" 2>/dev/null || true
touch "$APP"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" 2>/dev/null || true

echo
echo "  instalado em: $APP"
if [ ! -d "/Applications/Claude.app" ]; then
  echo
  echo "  atencao: o Claude Desktop ainda nao esta instalado."
  echo "  baixe em https://claude.ai/download e depois clique no Claude Infinit."
fi
echo
echo "  Abra o Launchpad ou a pasta Aplicativos e clique no Claude Infinit."
echo "  Cada clique abre mais um Claude, com login proprio."
echo "  Arraste o icone para o Dock para deixa-lo a mao."
