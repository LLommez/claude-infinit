# Claude Infinit

## Regra principal: alteração pedida = release entregue

Quando o Lucca pedir uma alteração neste repositório, o trabalho **não
termina no código**. Faça o ciclo inteiro, de uma vez, **sem perguntar e sem
pedir confirmação** — ele já autorizou isso de forma permanente:

1. **Implementar** a alteração.
2. **Testar**: `./tests/testa-seletor.sh` (tem que fechar com `falhas: 0`) e
   `bash -n` em `src/launcher.sh`, `install.sh`, `uninstall.sh` e
   `tests/testa-seletor.sh`.
3. **Bump do `VERSION`**: correção → patch; recurso novo → minor; quebra de
   compatibilidade → major. Atualize o `README.md` se o comportamento visível
   mudou (inclusive a contagem de testes citada nele).
4. **Commitar** direto na `main`, mensagem em português (ver estilo abaixo).
5. **Taguear e publicar**: `git tag -a v<VERSION> -m "..."`, push da `main` e
   push da tag. A tag `v*` dispara o workflow `release`, que roda os testes,
   monta o `.zip` e publica a release no GitHub. Confira com
   `gh run list --limit 1` que o run terminou em `success`.
6. **Atualizar a máquina dele**: `./install.sh` a partir do clone, e verificar
   que `~/Applications/Claude Infinit.app` ficou com a versão nova
   (`CFBundleShortVersionString` no `Info.plist`) e com o launcher idêntico ao
   do repo.

Só pare para perguntar se algo **falhar** (teste vermelho, workflow quebrado,
push recusado) ou se a alteração pedida for ambígua a ponto de mudar o produto.

## Duas contas do GitHub nesta máquina

O repositório é do **`LLommez`**, mas a conta ativa do `gh` costuma ser a
**`luccalommez`**, que só tem `pull` aqui. Um push com a conta errada morre com
`403 Permission denied`.

Antes do push, troque e depois **devolva a conta ativa ao estado original**:

```bash
gh auth switch --user LLommez
git push origin main && git push origin v<VERSION>
gh auth switch --user luccalommez
```

A `main` tem uma regra de "changes must be made through a pull request" que o
`LLommez` ignora por ser admin — o push passa e o GitHub só registra
`Bypassed rule violations`. É o fluxo esperado aqui: este repo é de um autor só
e não se usa PR.

## Estilo de commit

Português, sem emoji, sem `Co-Authored-By`. Título `Claude Infinit <versão>` nas
releases, ou uma linha curta no imperativo para alterações menores. No corpo,
explique **por que** a mudança existe e qual problema real ela resolve, não a
lista de arquivos tocados — o commit `e0e5dd6` (1.1.0) é a referência.

## Arquitetura, em uma frase

Cada instância é uma pasta `--user-data-dir` própria, logo um perfil separado.
O launcher nunca abre a mesma pasta duas vezes (o Claude Desktop não tem trava
de instância única, e dois processos no mesmo perfil corrompem o login): ele
varre o `ps`, protege a escolha do slot com uma trava atômica de `mkdir`, e
tira um novo retrato dos processos depois do seletor.

## Testes

`tests/testa-seletor.sh` roda numa pasta falsa (`CLAUDE_INFINIT_HOME`) e
**nunca toca nos perfis de verdade** do Lucca — que estão em
`~/Library/Application Support/Claude Infinit/instances` e não podem ser
apagados nem recriados em teste nenhum. O launcher expõe dois ganchos só para
isso: `CLAUDE_INFINIT_DRY_RUN=1` (imprime o slot em vez de abrir o app) e
`CLAUDE_INFINIT_FAKE_CHOICE="a|b"` (responde o seletor sem interface).
Alteração no seletor sem teste novo é alteração incompleta.
