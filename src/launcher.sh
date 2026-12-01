#!/bin/bash
# Claude Infinit - abre o Claude que voce escolher.
#
# Cada instancia e' uma pasta propria de dados, logo tem login, sessoes e
# configuracoes independentes. Clicar no app pergunta qual instancia abrir
# quando ha escolha a fazer; quando nao ha (primeiro uso, ou todas as
# instancias ja abertas), abre a proxima livre direto.
#
# Nunca abre duas vezes a mesma pasta de dados: o Claude Desktop nao tem
# trava de instancia unica, e dois processos no mesmo perfil corrompem o login.
#
# Variaveis de ambiente (opcionais):
#   CLAUDE_INFINIT_APP     caminho do Claude.app (padrao: /Applications/Claude.app)
#   CLAUDE_INFINIT_HOME    pasta das instancias
#   CLAUDE_INFINIT_MAX     teto de instancias    (padrao: 64)
#   CLAUDE_INFINIT_PICKER  auto | always | never (padrao: auto)
#   CLAUDE_INFINIT_SLOT    abre essa instancia e nao pergunta nada
#
# Para testes:
#   CLAUDE_INFINIT_DRY_RUN=1            imprime o slot em vez de abrir
#   CLAUDE_INFINIT_FAKE_CHOICE="a|b"    responde o seletor sem interface

set -uo pipefail

CLAUDE_APP="${CLAUDE_INFINIT_APP:-/Applications/Claude.app}"
BASE="${CLAUDE_INFINIT_HOME:-$HOME/Library/Application Support/Claude Infinit/instances}"
MAX="${CLAUDE_INFINIT_MAX:-64}"
PICKER="${CLAUDE_INFINIT_PICKER:-auto}"
SLOT_FIXO="${CLAUDE_INFINIT_SLOT:-}"
DRY_RUN="${CLAUDE_INFINIT_DRY_RUN:-}"
FAKE="${CLAUDE_INFINIT_FAKE_CHOICE:-}"
FAKE_ATIVO="${CLAUDE_INFINIT_FAKE_CHOICE+sim}"

RESERVA=30          # segundos que uma instancia recem-aberta fica reservada
LOCK="$BASE/.lock"

RENOMEAR="Renomear uma instancia..."
NOVA=""             # rotulo do item "nova instancia", montado no main
RESPOSTA=""         # ultima resposta do seletor
ESCOLHIDO=""        # slot escolhido no seletor
QUER_NOVA=0         # 1 quando a escolha foi "Nova instancia"
PS_SNAP=""
DETECTA_LOGIN=0     # 1 quando sabemos reconhecer um perfil logado
TENHO_TRAVA=0       # 1 somente enquanto ESTE processo e' o dono da trava

alerta() {
  liberar_trava
  # em DRY_RUN (testes) nao abre interface nenhuma: so' escreve no stderr
  [ -z "$DRY_RUN" ] && { /usr/bin/osascript -e "display alert \"Claude Infinit\" message \"$1\"" >/dev/null 2>&1 || true; }
  echo "claude-infinit: $1" >&2
  exit 1
}

# texto -> string de AppleScript (escapa a barra invertida antes das aspas)
escapa() { printf '%s' "$1" | sed -e 's/\\/\\\\/g' -e 's/"/\\"/g'; }

# 1) Retrato dos processos do Claude. Tirado uma vez para nao rodar um ps por
#    instancia, e tirado DE NOVO depois do seletor: entre a pergunta e a
#    resposta o mundo pode ter mudado.
#    O grep nunca casa consigo mesmo por causa do --user-data-dir: a linha do
#    proprio grep so' tem o caminho do app. O -ww impede o ps de cortar.
atualiza_ps() {
  PS_SNAP="$(ps -Awwo args= | grep -F "$CLAUDE_APP/Contents/MacOS/" || true)"
}
tem_processo() { printf '%s\n' "$PS_SNAP" | grep -qF -- "--user-data-dir=$1"; }

# 2) Foi reservada ha pouco? Um Claude leva alguns segundos para aparecer no
#    ps, entao sem isto dois cliques seguidos cairiam na mesma pasta.
reservada_agora() {
  local marca="$1/.claude-infinit-claim"
  [ -f "$marca" ] || return 1
  local idade=$(( $(date +%s) - $(stat -f %m "$marca" 2>/dev/null || echo 0) ))
  [ "$idade" -ge 0 ] && [ "$idade" -lt "$RESERVA" ]
}

ocupada() { reservada_agora "$1" || tem_processo "$1"; }

# --- o que sabemos sobre cada instancia ------------------------------------

usada()       { [ -f "$BASE/$1/config.json" ]; }
ultimo_uso()  { stat -f %m "$BASE/$1/config.json" 2>/dev/null || echo 0; }

# Marcas que o Claude Desktop grava no perfil depois do login. Sao chaves
# internas dele, podem mudar de versao: servem so' para um rotulo, e se
# nenhuma instancia tiver nenhuma delas (DETECTA_LOGIN=0) o rotulo e' omitido.
tem_login() {
  grep -q -e 'lastKnownAccountUuid' -e 'oauth:tokenCache' "$BASE/$1/config.json" 2>/dev/null
}

nome_de() {
  local arq="$BASE/$1/.claude-infinit-name" nome=""
  [ -f "$arq" ] || return 0
  IFS= read -r nome < "$arq" 2>/dev/null || true
  printf '%s' "$nome"
}

quando() {
  local t="$1"
  [ "$t" -gt 0 ] 2>/dev/null || { printf 'nunca aberta'; return; }
  local dia; dia="$(date -r "$t" +%F 2>/dev/null)"
  if [ "$dia" = "$(date +%F)" ]; then          printf 'usada hoje'
  elif [ "$dia" = "$(date -v-1d +%F)" ]; then  printf 'usada ontem'
  else printf 'usada em %s' "$(date -r "$t" +%d/%m)"; fi
}

# "3 - Trabalho" / "2 - sem login ainda" / "1 - usada hoje"
# O rotulo SEMPRE comeca com o numero do slot: e' assim que a escolha volta.
rotulo() {
  local n="$1" nome desc
  nome="$(nome_de "$n")"
  if [ -n "$nome" ]; then printf '%s - %s' "$n" "$nome"; return; fi
  if [ "$DETECTA_LOGIN" = 1 ] && ! tem_login "$n"; then desc='sem login ainda'
  else desc="$(quando "$(ultimo_uso "$n")")"; fi
  printf '%s - %s' "$n" "$desc"
}

# --- interface -------------------------------------------------------------

# pergunta <prompt> <rotulos separados por \n>  ->  RESPOSTA ("" = cancelou)
# Deixa a resposta numa global de proposito: assim nao roda em subshell e o
# CLAUDE_INFINIT_FAKE_CHOICE consegue andar a fila nos testes.
pergunta() {
  local prompt="$1" rotulos="$2" lista="" primeiro="" primeiro_cru="" item r

  while IFS= read -r r; do
    [ -n "$r" ] || continue
    item="\"$(escapa "$r")\""
    [ -n "$primeiro" ] || { primeiro="$item"; primeiro_cru="$r"; }
    [ -n "$lista" ] && lista="$lista, "
    lista="$lista$item"
  done <<< "$rotulos"
  [ -n "$lista" ] || { RESPOSTA=""; return 0; }

  if [ -n "$FAKE_ATIVO" ]; then
    RESPOSTA="${FAKE%%|*}"
    case "$FAKE" in *'|'*) FAKE="${FAKE#*|}";; *) FAKE="";; esac
    [ "$RESPOSTA" = '@@PRIMEIRO@@' ] && RESPOSTA="$primeiro_cru"
    return 0
  fi

  RESPOSTA="$(printf 'set escolha to choose from list {%s} with title "Claude Infinit" with prompt "%s" default items {%s} OK button name "Abrir" cancel button name "Cancelar"\nif escolha is false then return ""\nreturn item 1 of escolha\n' \
    "$lista" "$(escapa "$prompt")" "$primeiro" | /usr/bin/osascript - 2>/dev/null)" || RESPOSTA=""
}

# Pede um nome e grava em .claude-infinit-name. Nome vazio volta ao padrao.
renomear() {
  local rotulos="" n slot atual novo arq
  while IFS= read -r n; do
    [ -n "$n" ] || continue
    rotulos="$rotulos$(rotulo "$n")
"
  done <<< "$EXISTENTES"

  pergunta 'Renomear qual instancia?' "$rotulos"
  [ -n "$RESPOSTA" ] || return 0
  slot="${RESPOSTA%% *}"
  case "$slot" in ''|*[!0-9]*) return 0;; esac
  atual="$(nome_de "$slot")"

  if [ -n "$FAKE_ATIVO" ]; then
    novo="${FAKE%%|*}"
    case "$FAKE" in *'|'*) FAKE="${FAKE#*|}";; *) FAKE="";; esac
  else
    novo="$(printf 'set r to display dialog "Como chamar a instancia %s?" with title "Claude Infinit" default answer "%s" buttons {"Cancelar", "Salvar"} default button "Salvar"\nif button returned of r is "Cancelar" then return "@@CANCELOU@@"\nreturn text returned of r\n' \
      "$slot" "$(escapa "$atual")" | /usr/bin/osascript - 2>/dev/null)" || novo='@@CANCELOU@@'
  fi
  [ "$novo" = '@@CANCELOU@@' ] && return 0

  novo="$(printf '%s' "$novo" | tr -d '\n\r\t' | sed -e 's/^ *//' -e 's/ *$//')"
  arq="$BASE/$slot/.claude-infinit-name"
  if [ -z "$novo" ]; then
    [ -f "$arq" ] && rm -f -- "$arq"
    return 0
  fi
  mkdir -p "$BASE/$slot" 2>/dev/null || true
  printf '%s\n' "${novo:0:60}" > "$arq"
}

# Monta a lista, pergunta, e repete depois de um renomear.
# ESCOLHIDO = numero do slot, ou "" para a proxima livre. Retorna 1 se cancelou.
seletor() {
  local rotulos prompt n
  while :; do
    rotulos=""
    while IFS= read -r n; do
      [ -n "$n" ] || continue
      rotulos="$rotulos$(rotulo "$n")
"
    done <<< "$LIVRES"
    rotulos="$rotulos$NOVA
"
    [ -n "$EXISTENTES" ] && rotulos="$rotulos$RENOMEAR
"

    prompt='Qual Claude voce quer abrir?'
    [ -n "$ABERTAS" ] && prompt="$prompt   (ja abertas: $ABERTAS)"

    pergunta "$prompt" "$rotulos"
    case "$RESPOSTA" in
      '')          return 1 ;;
      "$RENOMEAR") renomear; continue ;;
      "$NOVA")     ESCOLHIDO=''; QUER_NOVA=1; return 0 ;;
      *)           ESCOLHIDO="${RESPOSTA%% *}"
                   case "$ESCOLHIDO" in ''|*[!0-9]*) return 1;; esac
                   return 0 ;;
    esac
  done
}

# --- trava -----------------------------------------------------------------

# Trava global. Sem ela, varios cliques simultaneos fazem a varredura antes
# de qualquer um reservar, e todos escolhem o mesmo slot. O mkdir e' atomico:
# exatamente um processo consegue criar a pasta.
#
# Duas regras que parecem detalhe e sao a diferenca entre funcionar e
# corromper um login:
#
# 1) So' o dono solta a trava. A 1.1.0 soltava em dois lugares -- no alerta e
#    no trap de saida --, entao um clique recusado apagava a trava DE OUTRO
#    processo: dois processos escolhiam slot ao mesmo tempo e abriam a mesma
#    pasta. Dava uma vez a cada ~15 rodadas de 20 cliques.
# 2) Trava orfa se reconhece pelo dono morto, nao pela idade. Roubar pela
#    idade tira a trava de quem ainda esta' no meio do trabalho, o que
#    reabre o mesmo buraco.
liberar_trava() {
  [ "$TENHO_TRAVA" = 1 ] || return 0
  TENHO_TRAVA=0
  rm -f "$LOCK/dono" 2>/dev/null || true
  rmdir "$LOCK" 2>/dev/null || true
}

# O dono da trava ainda esta' vivo? Sem arquivo de dono legivel, responde
# "nao" -- e quem pergunta exige tambem uma trava velha antes de roubar,
# para nao atropelar um dono que acabou de criar a pasta e ainda nao
# escreveu o pid.
dono_vivo() {
  local dono
  IFS= read -r dono < "$LOCK/dono" 2>/dev/null || return 1
  case "$dono" in ''|*[!0-9]*) return 1;; esac
  kill -0 "$dono" 2>/dev/null
}

pegar_trava() {
  local tentativas=0 idade roubos=0
  while ! mkdir "$LOCK" 2>/dev/null; do
    idade=$(( $(date +%s) - $(stat -f %m "$LOCK" 2>/dev/null || date +%s) ))
    # dono morto, ou dono preso ha' 10s: na pratica a trava esta' abandonada
    if { ! dono_vivo && [ "$idade" -gt 2 ]; } || [ "$tentativas" -gt 200 ]; then
      [ "$roubos" -lt 3 ] || return 1   # nao consigo tirar: segue sem a trava
      roubos=$((roubos + 1)); tentativas=0
      rm -f "$LOCK/dono" 2>/dev/null || true
      rmdir "$LOCK" 2>/dev/null || true
      continue
    fi
    tentativas=$((tentativas + 1))
    /bin/sleep 0.05
  done
  TENHO_TRAVA=1
  printf '%s\n' "$$" > "$LOCK/dono" 2>/dev/null || true
  trap liberar_trava EXIT INT TERM
  return 0
}

# Menor slot livre, reaproveitando perfis que existem e estao fechados.
# E' o caminho de quem nao usa o seletor: 4o clique devolve o Claude 1.
proxima_livre() {
  local n=1
  while [ "$n" -le "$MAX" ]; do
    ocupada "$BASE/$n" || { printf '%s' "$n"; return 0; }
    n=$((n + 1))
  done
  return 1
}

# Menor slot que nunca foi usado: "Nova instancia" tem que ser uma conta nova,
# e nao o perfil fechado de uma conta que voce ja' tem.
proxima_nova() {
  local n=1
  while [ "$n" -le "$MAX" ]; do
    if ! usada "$n" && ! ocupada "$BASE/$n"; then printf '%s' "$n"; return 0; fi
    n=$((n + 1))
  done
  return 1
}

# --- main ------------------------------------------------------------------

if [ ! -d "$CLAUDE_APP" ]; then
  alerta "Nao encontrei o Claude Desktop em $CLAUDE_APP.

Instale em claude.ai/download e clique aqui de novo."
fi

mkdir -p "$BASE" 2>/dev/null || alerta "Nao consegui criar a pasta de dados em:
$BASE"

atualiza_ps

# Levanta o estado de cada instancia que existe no disco.
EXISTENTES=""; LIVRES=""; ABERTAS=""
while IFS= read -r n; do
  [ -n "$n" ] || continue
  EXISTENTES="$EXISTENTES$n
"
  usada "$n" && tem_login "$n" && DETECTA_LOGIN=1
  if ocupada "$BASE/$n"; then
    ABERTAS="${ABERTAS:+$ABERTAS, }$n"
  elif usada "$n"; then
    LIVRES="$LIVRES$(tem_login "$n" && echo 1 || echo 0) $(ultimo_uso "$n") $n
"
  fi
done <<< "$(ls -1 "$BASE" 2>/dev/null | grep -E '^[0-9]+$' | sort -n)"

# Ordem da lista: primeiro as que tem login, e dentro disso da mais recente
# para a mais antiga. A primeira fica pre-selecionada, entao dar Enter reabre
# a conta que voce estava usando -- e nunca cai numa tela de login por acaso.
# (Se a deteccao de login nao funcionar, todas empatam e vale so' a recencia.)
LIVRES="$(printf '%s' "$LIVRES" | sort -k1,1nr -k2,2nr | awk 'NF{print $3}')"

if [ -n "$SLOT_FIXO" ]; then
  case "$SLOT_FIXO" in ''|*[!0-9]*) alerta "CLAUDE_INFINIT_SLOT precisa ser um numero.";; esac
  ESCOLHIDO="$SLOT_FIXO"
elif [ "$PICKER" = always ] || { [ "$PICKER" != never ] && [ -n "$LIVRES" ]; }; then
  NOVA="Nova instancia ($(proxima_nova || echo "$MAX"))"
  seletor || exit 0        # cancelou: nao abre nada
fi

pegar_trava
atualiza_ps                # o retrato de antes do seletor ja' envelheceu

if [ -n "$ESCOLHIDO" ]; then
  if ocupada "$BASE/$ESCOLHIDO"; then
    alerta "A instancia $ESCOLHIDO acabou de ser aberta.

Procure a janela dela, ou escolha outra."
  fi
  n="$ESCOLHIDO"
elif [ "$QUER_NOVA" = 1 ]; then
  n="$(proxima_nova)" || alerta "Voce chegou ao teto de $MAX instancias.

Aumente o teto com a variavel CLAUDE_INFINIT_MAX."
else
  n="$(proxima_livre)" || alerta "Voce ja tem $MAX instancias abertas ao mesmo tempo.

Feche alguma, ou aumente o teto com a variavel CLAUDE_INFINIT_MAX."
fi

dir="$BASE/$n"
mkdir -p "$dir" 2>/dev/null || alerta "Nao consegui criar a instancia $n em:
$dir"

# reserva o slot ANTES de soltar a trava
: > "$dir/.claude-infinit-claim"

liberar_trava
trap - EXIT INT TERM

if [ -n "$DRY_RUN" ]; then
  echo "abriria a instancia $n em: $dir"
  exit 0
fi

# exec substitui o processo, entao o trap EXIT nao roda: a trava ja' foi solta
exec /usr/bin/open -n -a "$CLAUDE_APP" --args --user-data-dir="$dir"
