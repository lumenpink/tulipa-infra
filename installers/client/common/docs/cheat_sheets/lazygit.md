# 🐙 Cola de Atalhos: Lazygit (Interface Git de Terminal)

Este guia rápido resume os principais atalhos para o **Lazygit**. O atalho marcado com **[Customizado]** foi adicionado para otimizar os seus commits usando Inteligência Artificial.

---

## 🗂️ Navegação Geral e Painéis

O Lazygit é dividido em 5 painéis principais na lateral esquerda:
1. **Status** (Status do repositório)
2. **Files** (Lista de arquivos alterados)
3. **Branches** (Ramos locais e remotos)
4. **Commits** (Histórico de alterações)
5. **Stash** (Alterações temporárias salvas)

| Tecla | Ação |
| :--- | :--- |
| **`Tab`** / **`Shift + Tab`** | Foca no painel seguinte / anterior da lista lateral |
| **`[1 - 5]`** | Pula diretamente para o painel correspondente (ex: `2` foca em Files) |
| **`j`** / **`k`** ou **`Setas`** | Move a seleção para baixo / cima dentro do painel |
| **`H`** / **`L`** ou **`Setas Esq/Dir`** | Rola a tela de Diff do arquivo (painel direito) para a esquerda / direita |
| **`PgUp`** / **`PgDn`** | Rola a tela de Diff do arquivo para cima / baixo |
| **`q`** | Fecha a janela de diálogo atual ou sai do Lazygit |
| **`?`** | Abre o menu de ajuda rápida com todos os atalhos disponíveis |

---

## 📄 Gerenciamento de Arquivos e Staging (Painel `Files`)

| Tecla | Ação |
| :--- | :--- |
| **`<Espaço>`** | Adiciona/Remove o arquivo atual no stage (`git add`/`git reset` individual) |
| **`a`** | Adiciona/Remove **todos** os arquivos modificados no stage (`git add -A`) |
| **`enter`** | Entra na visualização de diff detalhada por linha (permite stage parcial) |
| **`d`** | Descarta alterações no arquivo selecionado (pede confirmação) |
| **`g`** | **[Customizado]** Gera a mensagem de commit automaticamente usando o **Gemini** (Conventional Commits) e abre no editor para revisão. |
| **`c`** | Abre o diálogo clássico de commit do Lazygit |
| **`C`** | Executa o commit abrindo o editor de texto configurado no Git (`git commit -e`) |

---

## 🌿 Ramos e Merge (Painel `Branches`)

| Tecla | Ação |
| :--- | :--- |
| **`<Espaço>`** | Faz o checkout do branch selecionado |
| **`n`** | Cria um novo branch a partir do atual |
| **`d`** | Deleta o branch selecionado |
| **`M`** | Faz o merge do branch selecionado no branch atual |
| **`r`** | Faz o rebase do branch atual sobre o branch selecionado |
| **`F`** | Executa `git pull` para baixar alterações do servidor remoto |
| **`P`** | Executa `git push` para subir alterações para o servidor remoto |

---

## 📜 Histórico e Commits (Painel `Commits`)

| Tecla | Ação |
| :--- | :--- |
| **`enter`** | Exibe a lista de arquivos modificados neste commit |
| **`d`** | Executa o *revert* do commit selecionado |
| **`g`** | Executa o reset do branch atual para o commit selecionado |
| **`r`** | Renomeia (amenda) o texto da mensagem do commit selecionado |
| **`am`** | Adiciona as alterações atuais do stage ao commit anterior (*amend*) |
| **`Ctrl + z`** | Desfaz a última ação realizada no git (Undo) |

---

## 📥 Stash (Painel `Stash`)

| Tecla | Ação |
| :--- | :--- |
| **`s`** (no painel Files) | Salva as alterações atuais no stash |
| **`g`** (no painel Stash) | Aplica as alterações salvas (*stash pop*) |
| **`<Espaço>`** | Aplica o stash mas o mantém na lista (*stash apply*) |
| **`d`** | Deleta o stash selecionado (*stash drop*) |

---

## 🤖 Configurações do Gerador de Commits (Gemini)

Você pode personalizar o comportamento do atalho **`g`** usando variáveis do Git:

* **Idioma dos Commits:**
  * Configurar para **Português**: `git config commit.language pt`
  * Configurar para **Inglês** (padrão): `git config commit.language en`
  * *(Aceita a opção `--global` para aplicar a todos os repositórios)*

* **Limitação de Contexto (Evitar consumo excessivo de tokens):**
  * Define o limite máximo de caracteres do diff enviado para a API (padrão: `20000` caracteres, aprox. 5000 tokens). Se o diff for maior que o limite, ele será truncado automaticamente:
    `git config commit.maxdiff 15000`
  * *(Configurável por repositório ou globalmente com `--global`)*

---

## 💻 Uso Avulso no Terminal (`gengit`)

Você também pode utilizar o gerador de commits de forma avulsa diretamente no seu terminal (sem precisar abrir o Lazygit):

1. Adicione as alterações para a área de preparação do Git (`git add .` ou arquivos específicos).
2. Execute o comando no seu terminal:
   ```bash
   gengit
   ```
3. O script irá consultar o Gemini e abrir a mensagem gerada diretamente no seu editor padrão do Git (`$EDITOR`, como Vim ou Nano), permitindo que você revise ou faça ajustes no texto antes de salvar e fechar para confirmar o commit.


