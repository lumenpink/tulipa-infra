# 💚 Cola de Atalhos: Neovim / Vim (Editor de Texto)

Este guia rápido aborda a navegação essencial e atalhos fundamentais para o editor **Neovim** (e editores baseados em Vim).

---

## 🧭 Movimentação Básica (Modo Normal)

| Tecla | Movimento |
| :--- | :--- |
| **`h`** / **`l`** | Move um caractere para a esquerda / direita |
| **`j`** / **`k`** | Move uma linha para baixo / cima |
| **`w`** / **`b`** | Move para o início da próxima palavra / palavra anterior |
| **`e`** | Move para o final da palavra atual |
| **`0`** / **`$`** | Pula para o início / fim da linha |
| **`G`** | Pula para a última linha do arquivo |
| **`gg`** | Pula para a primeira linha do arquivo |
| **`Ctrl + d`** / **`Ctrl + u`** | Rola a tela meia página para baixo / cima |
| **`%`** | Pula para o par correspondente de parênteses/chaves `()`, `{}`, `[]` |

---

## ✍️ Edição e Inserção de Texto

| Tecla | Ação |
| :--- | :--- |
| **`i`** / **`I`** | Entra em modo de inserção sob o cursor / no início da linha |
| **`a`** / **`A`** | Entra em modo de inserção após o cursor / no fim da linha |
| **`o`** / **`O`** | Cria e entra em inserção em uma nova linha abaixo / acima da atual |
| **`r`** / **`R`** | Substitui um único caractere / entra em modo de substituição contínua |
| **`<Esc>`** | Volta para o Modo Normal |

---

## ✂️ Recortar, Copiar, Colar e Desfazer

| Tecla | Ação |
| :--- | :--- |
| **`x`** | Deleta o caractere sob o cursor |
| **`dw`** | Corta (deleta) a palavra atual |
| **`dd`** | Corta (deleta) a linha inteira |
| **`D`** | Corta (deleta) do cursor até o fim da linha |
| **`yw`** | Copia (yank) a palavra atual |
| **`yy`** | Copia a linha inteira |
| **`p`** / **`P`** | Cola o texto copiado/deletado após / antes do cursor |
| **`u`** | Desfaz a última ação (*undo*) |
| **`Ctrl + r`** | Refaz a última ação desfeita (*redo*) |

---

## 👁️ Modo Visual (Seleções)

| Tecla | Ação |
| :--- | :--- |
| **`v`** | Inicia seleção visual por caractere |
| **`V`** | Inicia seleção visual por linha inteira |
| **`Ctrl + v`** | Inicia seleção visual em bloco (vertical/colunas) |
| **`y`** | Copia a área selecionada |
| **`d`** | Deleta (corta) a área selecionada |
| **`>`** / **`<`** | Aumenta / diminui o recuo (indentação) do bloco selecionado |

---

## 🔍 Busca e Substituição

| Comando | Ação |
| :--- | :--- |
| **`/termo`** | Busca por `termo` para frente no arquivo |
| **`?termo`** | Busca por `termo` para trás no arquivo |
| **`n`** / **`N`** | Pula para o próximo / anterior resultado encontrado |
| **`*`** / **`#`** | Busca pela palavra sob o cursor para frente / trás |
| **`:%s/velho/novo/g`** | Substitui todas as ocorrências de `velho` por `novo` no arquivo |
| **`:%s/velho/novo/gc`** | Substitui todas as ocorrências pedindo confirmação para cada uma |

---

## 🪟 Divisão de Telas (Splits)

| Comando / Tecla | Ação |
| :--- | :--- |
| **`:sp`** ou **`:split`** | Divide a tela horizontalmente |
| **`:vsp`** ou **`:vsplit`** | Divide a tela verticalmente |
| **`Ctrl + w, h/j/k/l`** | Move o cursor para a janela da esquerda/baixo/cima/direita |
| **`Ctrl + w, q`** | Fecha a divisão atual |
| **`Ctrl + w, =`** | Redimensiona todas as divisões para tamanhos iguais |

---

## 💾 Comandos de Arquivo e Saída

| Comando | Ação |
| :--- | :--- |
| **`:w`** | Salva as alterações do arquivo |
| **`:q`** | Fecha o Neovim (falha se houver alterações não salvas) |
| **`:wq`** ou **`:x`** | Salva as alterações e fecha o editor |
| **`:q!`** | Fecha o editor descartando todas as alterações não salvas |
| **`:w arquivo.txt`** | Salva uma cópia como `arquivo.txt` (Salvar Como) |
