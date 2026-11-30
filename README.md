<div align="center">

<img src="assets/icon-preview.png" width="128" alt="Claude Infinit">

# Claude Infinit

**Quantos Claude Desktop você quiser, no mesmo Mac, cada um com seu próprio login.**

Baixe, clique. Cada clique abre mais um.

</div>

---

> *English: macOS launcher that opens unlimited independent Claude Desktop instances, each with its own login, sessions and settings. One click per instance. Install with the one-liner below.*

## O problema

O Claude Desktop tem um login só. Se você usa uma conta do trabalho e uma pessoal, vive
saindo de uma pra entrar na outra.

## A solução

O Claude Infinit é um ícone preto e branco que fica do lado do seu Claude laranja de sempre.

```
1º clique  →  Claude 1   (faça login na conta A)
2º clique  →  Claude 2   (faça login na conta B)
3º clique  →  Claude 3   (conta C, ou um cliente, ou sei lá)
                         ...e assim por diante

fechou o Claude 1?
4º clique  →  Claude 1   de volta, login intacto
```

Cada instância é uma janela separada, com login, conversas, MCPs e configurações
independentes. Elas não se enxergam.

## Instalar

Cole no Terminal:

```bash
curl -fsSL https://raw.githubusercontent.com/LLommez/claude-infinit/main/install.sh | bash
```

Pronto. O Claude Infinit aparece na pasta **Aplicativos** e no Launchpad.
Arraste pro Dock e clique à vontade.

<details>
<summary>Prefere baixar o app pronto, sem Terminal?</summary>

<br>

Baixe o `.zip` na página de [**Releases**](https://github.com/LLommez/claude-infinit/releases),
descompacte e arraste o `Claude Infinit.app` pra pasta Aplicativos.

Só que aí tem um pedágio do macOS: como o app não é assinado com uma conta paga de
desenvolvedor da Apple, o Gatekeeper bloqueia no primeiro clique. Para liberar:

1. Clique no app. Vai aparecer um aviso dizendo que o app não pôde ser verificado.
2. Abra **Ajustes do Sistema → Privacidade e Segurança**.
3. Role até embaixo e clique em **Abrir Mesmo Assim**.

Isso é só na primeira vez. **O instalador do Terminal não passa por nada disso**,
porque monta o app direto na sua máquina — nunca é "baixado da internet" do ponto
de vista do macOS. É por isso que ele é o caminho recomendado.

</details>

### Requisitos

- macOS 11 ou mais novo
- [Claude Desktop](https://claude.ai/download) instalado em `/Applications/Claude.app`

## Como funciona

Três linhas de verdade:

1. O Claude Desktop é um app Electron, e Electron aceita `--user-data-dir`.
2. Apontar para uma pasta diferente = um perfil totalmente separado.
3. O launcher descobre qual perfil não está rodando e abre aquele.

```bash
open -n -a /Applications/Claude.app --args --user-data-dir=<pasta da instância>
```

### O detalhe que não é óbvio

O Claude Desktop **não tem trava de instância única**. Se você abrir a mesma pasta
de dados duas vezes, ganha dois processos escrevendo no mesmo perfil — e isso
corrompe o login.

O Claude Infinit nunca deixa isso acontecer. Antes de abrir, ele varre os processos
em execução, e a escolha do slot é protegida por uma trava atômica — mesmo que você
clique dez vezes em um segundo, cada clique cai em uma instância diferente.

## Onde ficam seus dados

```
~/Library/Application Support/Claude Infinit/instances/1
~/Library/Application Support/Claude Infinit/instances/2
~/Library/Application Support/Claude Infinit/instances/3
```

Cada pasta é um perfil completo: cookies, sessões, `claude_desktop_config.json`.

**O Claude Infinit nunca toca no seu Claude original.** Nem no app em
`/Applications/Claude.app`, nem nos dados dele em `~/Library/Application Support/Claude`.
Seu Claude de sempre continua exatamente como está.

## Desinstalar

```bash
curl -fsSL https://raw.githubusercontent.com/LLommez/claude-infinit/main/uninstall.sh | bash
```

Isso remove só o app. **Seus logins continuam salvos** — se reinstalar, estão todos lá.

Para apagar os logins também, clone o repositório e rode `./uninstall.sh --purge`
(ele pede confirmação digitada antes de apagar qualquer coisa).

## Ajustes

| Variável | O que faz | Padrão |
|---|---|---|
| `CLAUDE_INFINIT_MAX` | Teto de instâncias simultâneas | `64` |
| `CLAUDE_INFINIT_HOME` | Onde ficam os perfis | `~/Library/Application Support/Claude Infinit/instances` |
| `CLAUDE_INFINIT_APP` | Caminho do Claude Desktop | `/Applications/Claude.app` |
| `CLAUDE_INFINIT_DEST` | Onde instalar o app | `~/Applications` |

## Para desenvolver

```bash
git clone https://github.com/LLommez/claude-infinit.git
cd claude-infinit
./build.sh          # monta dist/Claude Infinit.app e o .zip
./install.sh        # instala a partir do clone
```

Regenerar o ícone a partir do Claude instalado (precisa de `pip install Pillow`):

```bash
python3 tools/make-icon.py
```

Publicar uma release: atualize o arquivo `VERSION`, commite, e empurre a tag.
O GitHub Actions monta e publica o `.zip` sozinho.

```bash
git tag v1.0.1 && git push origin v1.0.1
```

## Avisos

Projeto **não oficial**, sem qualquer vínculo com a Anthropic. "Claude" é marca da
Anthropic; o ícone preto e branco é derivado do ícone do app para identificar o
launcher, e nada mais.

Isto aqui não burla nada: você continua precisando de uma conta válida em cada
instância, e cada uma respeita os limites do plano dela.

## Licença

MIT — veja [LICENSE](LICENSE).
