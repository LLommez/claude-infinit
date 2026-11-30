#!/bin/bash
# Remove o Claude Infinit. Por padrao NAO apaga seus logins e sessoes.
#   ./uninstall.sh            remove so' o app
#   ./uninstall.sh --purge    remove tambem as instancias (pergunta antes)
set -euo pipefail

DEST="${CLAUDE_INFINIT_DEST:-$HOME/Applications}"
APP="$DEST/Claude Infinit.app"
BASE="${CLAUDE_INFINIT_HOME:-$HOME/Library/Application Support/Claude Infinit}"

if [ -e "$APP" ]; then
  rm -rf "$APP"
  echo "removido: $APP"
else
  echo "nada a remover em: $APP"
fi

if [ "${1:-}" = "--purge" ]; then
  if [ -d "$BASE" ]; then
    echo
    echo "ATENCAO: isto apaga TODOS os logins e sessoes das suas instancias em:"
    echo "  $BASE"
    printf "Digite APAGAR para confirmar: "
    read -r resposta
    if [ "$resposta" = "APAGAR" ]; then
      rm -rf "$BASE"
      echo "apagado: $BASE"
    else
      echo "cancelado, nada foi apagado."
    fi
  fi
else
  if [ -d "$BASE" ]; then
    echo
    echo "Seus logins e sessoes continuam em:"
    echo "  $BASE"
    echo "Para apaga-los tambem, rode: ./uninstall.sh --purge"
  fi
fi
