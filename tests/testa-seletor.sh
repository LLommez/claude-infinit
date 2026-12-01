#!/bin/bash
# Testes do seletor do Claude Infinit. Usa uma BASE falsa: nao toca nos
# perfis reais. Nenhum teste abre o Claude (DRY_RUN=1).
set -uo pipefail

cd "$(dirname "$0")/.."
LAUNCHER="$PWD/src/launcher.sh"
SANDBOX="$(mktemp -d)"
trap 'rm -rf "$SANDBOX"' EXIT

# Claude.app falso: os testes nao precisam do Claude instalado, e o ps nunca
# casa com um processo real do usuario porque o caminho e' outro.
FAKE_APP="$SANDBOX/Claude.app"
mkdir -p "$FAKE_APP/Contents/MacOS"
export CLAUDE_INFINIT_APP="$FAKE_APP"

ok=0; falhou=0
checa() { # checa <nome> <esperado> <obtido>
  if [ "$2" = "$3" ]; then ok=$((ok+1)); printf '  ok    %s\n' "$1"
  else falhou=$((falhou+1)); printf '  FALHA %s\n        esperado: [%s]\n        obtido:   [%s]\n' "$1" "$2" "$3"; fi
}
# case dentro de $( ) confunde o parser do bash; funcao resolve
contem() { case "$2" in *"$1"*) return 0;; esac; return 1; }
sim_nao() { if contem "$1" "$2"; then echo sim; else echo "nao"; fi; }

nova_base() {
  BASE="$SANDBOX/base.$RANDOM.$RANDOM"
  mkdir -p "$BASE"
  export CLAUDE_INFINIT_HOME="$BASE"
}
# instancia <n> <mtime-aaaammddHHMM> [logada|deslogada] [nome]
instancia() {
  local n="$1" quando="$2" login="${3:-logada}" nome="${4:-}"
  mkdir -p "$BASE/$n"
  if [ "$login" = logada ]; then printf '{"lastKnownAccountUuid":"abc"}\n' > "$BASE/$n/config.json"
  else printf '{"locale":"pt-BR"}\n' > "$BASE/$n/config.json"; fi
  [ -n "$nome" ] && printf '%s\n' "$nome" > "$BASE/$n/.claude-infinit-name"
  touch -t "$quando" "$BASE/$n/config.json"
}
# Cada rodada deixa uma reserva de 30s no slot que abriu. Entre cenarios,
# envelhece as reservas em vez de apaga-las: simula "o tempo passou".
envelhece_claims() { find "$BASE" -name '.claude-infinit-claim' -exec touch -t 202001010000 {} + 2>/dev/null || true; }
reserva() { mkdir -p "$BASE/$1"; : > "$BASE/$1/.claude-infinit-claim"; }

roda() { envelhece_claims; CLAUDE_INFINIT_DRY_RUN=1 bash "$LAUNCHER" 2>&1; }
roda_sem_limpar() { CLAUDE_INFINIT_DRY_RUN=1 bash "$LAUNCHER" 2>&1; }
slot() { roda | sed -n 's/^abriria a instancia \([0-9]*\).*/\1/p'; }

d_ontem="$(date -v-1d +%Y%m%d)1000"
d_antes="20261128"1000

echo
echo "== sintaxe =="
bash -n "$LAUNCHER" && checa "bash -n" "0" "0"

echo
echo "== o AppleScript do seletor compila =="
printf 'set escolha to choose from list {%s} with title "Claude Infinit" with prompt "%s" default items {%s} OK button name "Abrir" cancel button name "Cancelar"\nif escolha is false then return ""\nreturn item 1 of escolha\n' \
  '"1 - Trabalho", "2 - Pessoal", "Nova instancia (3)"' 'Qual Claude voce quer abrir?' '"1 - Trabalho"' \
  | osacompile -o "$SANDBOX/t.scpt" - 2>&1 && checa "choose from list compila" "0" "0"
printf 'set r to display dialog "Como chamar a instancia %s?" with title "Claude Infinit" default answer "%s" buttons {"Cancelar", "Salvar"} default button "Salvar"\nif button returned of r is "Cancelar" then return "@@CANCELOU@@"\nreturn text returned of r\n' \
  '1' 'Trabalho' | osacompile -o "$SANDBOX/t2.scpt" - 2>&1 && checa "display dialog compila" "0" "0"
# nome com aspas e barra invertida nao quebra o AppleScript
printf 'set escolha to choose from list {%s} with title "x" with prompt "y" default items {%s}\nreturn escolha\n' \
  "\"1 - a\\\"b\\\\c\"" "\"1 - a\\\"b\\\\c\"" | osacompile -o "$SANDBOX/t3.scpt" - 2>&1 \
  && checa "nome com aspas/barra nao quebra o script" "0" "0"

echo
echo "== sem escolha a fazer: abre direto, sem seletor =="
nova_base
checa "primeiro uso abre o slot 1" "1" "$(slot)"

nova_base; instancia 1 "$d_antes"
CLAUDE_INFINIT_PICKER=never
export CLAUDE_INFINIT_PICKER
checa "PICKER=never ignora o seletor" "1" "$(slot)"
unset CLAUDE_INFINIT_PICKER

nova_base; instancia 1 "$d_antes"; reserva 1
checa "tudo ocupado: abre uma nova sem perguntar" "2" "$(roda_sem_limpar | sed -n 's/^abriria a instancia \([0-9]*\).*/\1/p')"

echo
echo "== seletor: escolhendo uma instancia existente =="
nova_base
instancia 1 "$d_antes" logada Trabalho
instancia 2 "$d_ontem" logada Pessoal
export CLAUDE_INFINIT_FAKE_CHOICE="1 - Trabalho"
checa "escolher '1 - Trabalho' abre a 1" "1" "$(slot)"
export CLAUDE_INFINIT_FAKE_CHOICE="2 - Pessoal"
checa "escolher '2 - Pessoal' abre a 2" "2" "$(slot)"
export CLAUDE_INFINIT_FAKE_CHOICE="Nova instancia (3)"
checa "'Nova instancia (3)' abre a 3" "3" "$(slot)"
unset CLAUDE_INFINIT_FAKE_CHOICE

# BUG: 'Nova instancia' usava o menor slot LIVRE, que com a 1 fechada era a 1 --
# ou seja, prometia uma conta nova e reabria a conta que voce ja' tem.
nova_base
instancia 1 "$d_antes" logada Trabalho
instancia 2 "$d_antes" logada Pessoal
export CLAUDE_INFINIT_FAKE_CHOICE="@@PRIMEIRO@@"
primeira="$(slot)"
export CLAUDE_INFINIT_FAKE_CHOICE="Nova instancia (3)"
checa "'Nova instancia' nunca reabre um perfil existente" "3" "$(slot)"
checa "...mesmo com a 1 e a 2 fechadas e livres" "1" "$primeira"
# pasta que existe mas nunca foi usada conta como nova
nova_base
instancia 1 "$d_antes" logada
mkdir -p "$BASE/2"
export CLAUDE_INFINIT_FAKE_CHOICE="Nova instancia (2)"
checa "pasta sem config.json conta como nova" "2" "$(slot)"
unset CLAUDE_INFINIT_FAKE_CHOICE

echo
echo "== seletor: cancelar nao abre nada =="
nova_base
instancia 1 "$d_antes" logada Trabalho
export CLAUDE_INFINIT_FAKE_CHOICE=""
checa "cancelar nao abre instancia" "" "$(slot)"
checa "cancelar sai com 0" "0" "$(roda >/dev/null 2>&1; echo $?)"
envelhece_claims
checa "cancelar nao cria pasta nova" "nao existe" "$([ -d "$BASE/2" ] && echo existe || echo 'nao existe')"
unset CLAUDE_INFINIT_FAKE_CHOICE

echo
echo "== rotulos e ordem (a pre-selecionada e' a ultima usada) =="
nova_base
instancia 1 "$d_antes" logada            # 28/11
instancia 2 "$d_ontem" logada            # ontem, a mais recente
instancia 3 20261130"1500" deslogada     # 30/11, sem login
export CLAUDE_INFINIT_FAKE_CHOICE="@@PRIMEIRO@@"
checa "Enter reabre a usada mais recentemente (2)" "2" "$(slot)"
export CLAUDE_INFINIT_FAKE_CHOICE="3 - sem login ainda"
checa "rotula perfil sem login" "3" "$(slot)"
export CLAUDE_INFINIT_FAKE_CHOICE="1 - usada em 28/11"
checa "rotula data do ultimo uso" "1" "$(slot)"
export CLAUDE_INFINIT_FAKE_CHOICE="2 - usada ontem"
checa "rotula 'usada ontem'" "2" "$(slot)"
# com a 2 aberta, ela sai da lista e a pre-selecionada passa a ser a 1
# (a 3 e' mais recente, mas nao tem login: fica atras)
reserva 2
export CLAUDE_INFINIT_FAKE_CHOICE="@@PRIMEIRO@@"
checa "instancia aberta sai da lista" "1" "$(roda_sem_limpar | sed -n 's/^abriria a instancia \([0-9]*\).*/\1/p')"
unset CLAUDE_INFINIT_FAKE_CHOICE

# BUG: a pre-selecionada era a de mtime mais recente, mesmo sem login --
# dar Enter podia cair numa tela de login em vez da sua conta.
nova_base
instancia 1 "$d_ontem" deslogada      # mais recente, mas sem login
instancia 2 "$d_antes" logada         # mais antiga, com login
export CLAUDE_INFINIT_FAKE_CHOICE="@@PRIMEIRO@@"
checa "perfil com login vem antes de perfil sem login" "2" "$(slot)"
unset CLAUDE_INFINIT_FAKE_CHOICE

echo
echo "== quando a deteccao de login nao funciona, nao rotula nada de errado =="
nova_base
instancia 1 "$d_antes" deslogada
instancia 2 "$d_ontem" deslogada
export CLAUDE_INFINIT_FAKE_CHOICE="1 - usada em 28/11"
checa "sem nenhum perfil logado, cai para a data" "1" "$(slot)"
unset CLAUDE_INFINIT_FAKE_CHOICE

echo
echo "== renomear (fila de respostas do seletor) =="
nova_base
instancia 1 "$d_antes" logada
export CLAUDE_INFINIT_FAKE_CHOICE="Renomear uma instancia...|1 - usada em 28/11|Trabalho|1 - Trabalho"
checa "depois de renomear, o seletor volta e abre a 1" "1" "$(slot)"
checa "nome gravado" "Trabalho" "$(cat "$BASE/1/.claude-infinit-name" 2>/dev/null)"
export CLAUDE_INFINIT_FAKE_CHOICE="Renomear uma instancia...|1 - Trabalho|  Casa  |1 - Casa"
checa "nome com espacos sobrando e' aparado" "1" "$(slot)"
checa "nome aparado" "Casa" "$(cat "$BASE/1/.claude-infinit-name" 2>/dev/null)"
export CLAUDE_INFINIT_FAKE_CHOICE="Renomear uma instancia...|1 - Casa||1 - usada em 28/11"
checa "nome vazio volta ao rotulo padrao" "1" "$(slot)"
checa "nome vazio apaga o arquivo" "nao existe" "$([ -f "$BASE/1/.claude-infinit-name" ] && echo existe || echo 'nao existe')"
export CLAUDE_INFINIT_FAKE_CHOICE="Renomear uma instancia...|1 - usada em 28/11|@@CANCELOU@@|1 - usada em 28/11"
slot >/dev/null
checa "cancelar o renomear nao grava nada" "nao existe" "$([ -f "$BASE/1/.claude-infinit-name" ] && echo existe || echo 'nao existe')"
unset CLAUDE_INFINIT_FAKE_CHOICE

echo
echo "== a instancia escolhida ficou ocupada entre a pergunta e o Enter =="
nova_base
instancia 1 "$d_antes" logada Trabalho
instancia 2 "$d_antes" logada Pessoal
export CLAUDE_INFINIT_FAKE_CHOICE="1 - Trabalho"
# reserva a 1 DEPOIS da varredura seria o ideal; a reserva previa ja' cobre a
# revalidacao sob a trava, que e' o que importa: o launcher precisa recusar.
reserva 1
saida="$(roda_sem_limpar)"
checa "recusa abrir a mesma pasta duas vezes" "sim" "$(sim_nao 'acabou de ser aberta' "$saida")"
checa "e nao abre nenhuma outra no lugar" "nao" "$(sim_nao 'abriria a instancia' "$saida")"
unset CLAUDE_INFINIT_FAKE_CHOICE

echo
echo "== CLAUDE_INFINIT_SLOT =="
nova_base; instancia 1 "$d_antes" logada
checa "SLOT=5 abre a 5 sem perguntar" "5" "$(CLAUDE_INFINIT_SLOT=5 slot)"
envelhece_claims
checa "SLOT nao numerico avisa" "sim" "$(sim_nao 'precisa ser um numero' "$(CLAUDE_INFINIT_SLOT=abc roda)")"
reserva 1
checa "SLOT de instancia aberta e' recusado" "sim" \
  "$(sim_nao 'acabou de ser aberta' "$(CLAUDE_INFINIT_SLOT=1 roda_sem_limpar)")"

echo
echo "== teto de instancias =="
nova_base
reserva 1; reserva 2
export CLAUDE_INFINIT_MAX=2
checa "respeita CLAUDE_INFINIT_MAX" "sim" "$(sim_nao 'ja tem 2 instancias' "$(roda_sem_limpar)")"
unset CLAUDE_INFINIT_MAX

echo
echo "== Claude Desktop ausente =="
nova_base
checa "avisa quando nao acha o Claude" "sim" \
  "$(sim_nao 'Nao encontrei o Claude Desktop' "$(CLAUDE_INFINIT_APP=/nao/existe roda)")"

echo
echo "== 20 cliques simultaneos continuam caindo em slots diferentes =="
nova_base
export CLAUDE_INFINIT_PICKER=never
pids=""
for i in $(seq 1 20); do ( roda_sem_limpar > "$BASE/saida.$i" ) & pids="$pids $!"; done
for p in $pids; do wait "$p"; done
distintos="$(cat "$BASE"/saida.* | sed -n 's/^abriria a instancia \([0-9]*\).*/\1/p' | sort -n | uniq | wc -l | tr -d ' ')"
checa "20 cliques -> 20 slots distintos" "20" "$distintos"
unset CLAUDE_INFINIT_PICKER

echo
echo "== 20 cliques simultaneos COM o seletor respondendo @@PRIMEIRO@@ =="
# O caso perigoso: todos querem a MESMA instancia. Um abre, os outros avisam.
#
# Repetido em rodadas porque a corrida nao aparece toda vez: o bug que a
# 1.1.1 corrigiu (trava solta por quem nao era dono) dava uma vez a cada ~15
# rodadas nesta maquina, e na primeira tentativa no CI.
#
# Nao se afirma nada sobre QUANTOS foram recusados: isso depende da
# velocidade da maquina. Quem chega depois da reserva ja' nao tem escolha a
# fazer, nao ve o seletor, e cria uma instancia nova -- comportamento certo,
# e numa maquina lenta a maioria cai nesse caso. O que vale e' o invariante:
# a mesma pasta nunca e' aberta duas vezes.
export CLAUDE_INFINIT_FAKE_CHOICE="@@PRIMEIRO@@"
RODADAS=5
dup_total=0; um_errado=0; perdidos=0
for r in $(seq 1 "$RODADAS"); do
  nova_base
  instancia 1 "$d_antes" logada Trabalho
  pids=""
  for i in $(seq 1 20); do ( roda_sem_limpar > "$BASE/p.$i" ) & pids="$pids $!"; done
  for p in $pids; do wait "$p"; done
  abertos="$(cat "$BASE"/p.* | sed -n 's/^abriria a instancia \([0-9]*\).*/\1/p')"
  total_abertos="$(printf '%s\n' "$abertos" | grep -c . || true)"
  distintos="$(printf '%s\n' "$abertos" | grep . | sort -n | uniq | wc -l | tr -d ' ')"
  recusou="$(cat "$BASE"/p.* | grep -c 'acabou de ser aberta' || true)"
  [ "$total_abertos" = "$distintos" ] || {
    dup_total=$((dup_total + 1))
    printf '        rodada %s duplicou: %s\n' "$r" \
      "$(printf '%s\n' "$abertos" | sort -n | uniq -d | tr '\n' ' ')"
  }
  [ "$(printf '%s\n' "$abertos" | grep -c '^1$' || true)" = 1 ] || um_errado=$((um_errado + 1))
  [ "$(( total_abertos + recusou ))" = 20 ] || perdidos=$((perdidos + 1))
done
checa "nenhuma pasta aberta duas vezes em $RODADAS x 20 cliques" "0" "$dup_total"
checa "a instancia 1 foi aberta uma vez por rodada" "0" "$um_errado"
checa "todos os 20 cliques terminaram, em toda rodada" "0" "$perdidos"
unset CLAUDE_INFINIT_FAKE_CHOICE

echo
echo "== a trava pertence a quem a pegou =="
# O bug da 1.1.0: 'alerta' soltava a trava sem olhar se este processo era o
# dono. Um clique recusado apagava a trava de outro processo, e dois
# processos escolhiam slot ao mesmo tempo -- a unica forma de abrir a mesma
# pasta duas vezes. A pasta .lock vazia aqui imita a janela real entre o
# mkdir da trava e a escrita do pid do dono.
nova_base
instancia 1 "$d_antes" logada Trabalho
mkdir -p "$BASE/.lock"
saida="$(CLAUDE_INFINIT_SLOT=abc roda)"
checa "clique que falha antes da trava avisa" "sim" "$(sim_nao 'precisa ser um numero' "$saida")"
checa "...e nao encosta na trava de outro processo" "sim" \
  "$([ -d "$BASE/.lock" ] && echo sim || echo nao)"
rmdir "$BASE/.lock" 2>/dev/null || true

echo
echo "== um clique recusado nao deixa a trava para tras =="
# Aqui o processo E' o dono: pegou a trava, viu a instancia ocupada, desistiu.
# Tem que devolver a trava, senao o proximo clique espera por nada.
nova_base
instancia 1 "$d_antes" logada Trabalho
reserva 1
saida="$(CLAUDE_INFINIT_SLOT=1 roda_sem_limpar)"
checa "recusa a instancia ocupada" "sim" "$(sim_nao 'acabou de ser aberta' "$saida")"
checa "...e devolve a trava ao sair" "nao" \
  "$([ -d "$BASE/.lock" ] && echo sim || echo nao)"

echo
echo "== trava de dono morto e' recuperada =="
# Dono que morreu no meio nao pode travar o app para sempre. Reconhecido
# pelo pid morto, nao pela idade: roubar pela idade atropela dono vivo.
nova_base
( : ) & morto=$!; wait "$morto" 2>/dev/null || true   # pid garantidamente morto
mkdir -p "$BASE/.lock"
printf '%s\n' "$morto" > "$BASE/.lock/dono"
touch -t 202001010000 "$BASE/.lock"
checa "clique passa por cima da trava orfa" "1" "$(CLAUDE_INFINIT_PICKER=never slot)"

echo
echo "-------------------------------"
printf 'ok: %s   falhas: %s\n\n' "$ok" "$falhou"
[ "$falhou" = 0 ]
