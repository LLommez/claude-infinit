#!/bin/bash
# Claude Infinit - abre o proximo Claude livre.
#
# Cada instancia e' uma pasta propria de dados, logo tem login, sessoes e
# configuracoes independentes. Clicar no app abre a primeira instancia que
# NAO estiver rodando; se todas estiverem, cria mais uma.
#
# Nunca abre duas vezes a mesma pasta de dados: o Claude Desktop nao tem
# trava de instancia unica, e dois processos no mesmo perfil corrompem o login.
#
# Variaveis de ambiente (opcionais):
#   CLAUDE_INFINIT_APP   caminho do Claude.app  (padrao: /Applications/Claude.app)
#   CLAUDE_INFINIT_HOME  pasta das instancias
#   CLAUDE_INFINIT_MAX   teto de instancias     (padrao: 64)

set -uo pipefail

CLAUDE_APP="${CLAUDE_INFINIT_APP:-/Applications/Claude.app}"
BASE="${CLAUDE_INFINIT_HOME:-$HOME/Library/Application Support/Claude Infinit/instances}"
MAX="${CLAUDE_INFINIT_MAX:-64}"
RESERVA=30   # segundos que uma instancia recem-aberta fica reservada

alerta() {
  rmdir "${LOCK:-/nao-existe}" 2>/dev/null || true
  /usr/bin/osascript -e "display alert \"Claude Infinit\" message \"$1\"" >/dev/null 2>&1 || true
  echo "claude-infinit: $1" >&2
  exit 1
}

if [ ! -d "$CLAUDE_APP" ]; then
  alerta "Nao encontrei o Claude Desktop em $CLAUDE_APP.

Instale em claude.ai/download e clique aqui de novo."
fi

# 1) Ja existe um processo do Claude com esse --user-data-dir?
#    Os dois greps encadeados nunca casam consigo mesmos: o primeiro so' tem
#    o caminho do app nos proprios argumentos, o segundo so' tem o
#    --user-data-dir. O -ww impede o ps de cortar a linha.
tem_processo() {
  ps -Awwo args= \
    | grep -F "$CLAUDE_APP/Contents/MacOS/" \
    | grep -qF -- "--user-data-dir=$1"
}

# 2) Foi reservada ha pouco? Um Claude leva alguns segundos para aparecer no
#    ps, entao sem isto dois cliques seguidos cairiam na mesma pasta.
reservada_agora() {
  local marca="$1/.claude-infinit-claim"
  [ -f "$marca" ] || return 1
  local idade=$(( $(date +%s) - $(stat -f %m "$marca" 2>/dev/null || echo 0) ))
  [ "$idade" -ge 0 ] && [ "$idade" -lt "$RESERVA" ]
}

ocupada() { reservada_agora "$1" || tem_processo "$1"; }

mkdir -p "$BASE" 2>/dev/null || alerta "Nao consegui criar a pasta de dados em:
$BASE"

# 3) Trava global. Sem ela, varios cliques simultaneos fazem a varredura
#    antes de qualquer um reservar, e todos escolhem o mesmo slot. O mkdir
#    e' atomico: exatamente um processo consegue criar a pasta.
LOCK="$BASE/.lock"
liberar_trava() { rmdir "$LOCK" 2>/dev/null || true; }

tentativas=0
while ! mkdir "$LOCK" 2>/dev/null; do
  # trava orfa de um processo que morreu no meio
  idade_lock=$(( $(date +%s) - $(stat -f %m "$LOCK" 2>/dev/null || date +%s) ))
  if [ "$idade_lock" -gt 15 ]; then
    rmdir "$LOCK" 2>/dev/null || true
    continue
  fi
  tentativas=$((tentativas + 1))
  if [ "$tentativas" -gt 200 ]; then
    break   # 10s esperando: segue sem a trava em vez de travar o clique
  fi
  /bin/sleep 0.05
done
trap liberar_trava EXIT INT TERM

n=1
while [ "$n" -le "$MAX" ]; do
  dir="$BASE/$n"
  ocupada "$dir" || break
  n=$((n + 1))
done

if [ "$n" -gt "$MAX" ]; then
  alerta "Voce ja tem $MAX instancias abertas ao mesmo tempo.

Feche alguma, ou aumente o teto com a variavel CLAUDE_INFINIT_MAX."
fi

mkdir -p "$dir" 2>/dev/null || alerta "Nao consegui criar a instancia $n em:
$dir"

# reserva o slot ANTES de soltar a trava
: > "$dir/.claude-infinit-claim"

# exec substitui o processo, entao o trap EXIT nao roda: libera na mao
liberar_trava
trap - EXIT INT TERM

exec /usr/bin/open -n -a "$CLAUDE_APP" --args --user-data-dir="$dir"
