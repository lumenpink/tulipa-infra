# ✉️ Cola de Atalhos: Aerc (Cliente de E-mail de Terminal)

Este guia prático resume os principais atalhos de teclado para o cliente de e-mail **Aerc**. Atalhos marcados com **[Customizado]** foram adicionados para otimizar o seu fluxo de e-mail local.

---

## 📥 Navegação e Status da Lista de Mensagens

| Atalho | Ação | Contexto |
| :--- | :--- | :--- |
| **`j`** / **`k`** | Move a seleção para baixo / cima | Lista de Mensagens |
| **`g`** / **`G`** | Pula para a primeira / última mensagem | Lista de Mensagens |
| **`J`** / **`K`** | Muda para a próxima / anterior pasta física | Lista de Mensagens |
| **`H`** / **`L`** | Recolhe / expande uma pasta (Layout de árvore) | Lista de Mensagens |
| **`i`** | **[Customizado]** Marca e-mail como **Lido** e pula para o próximo | Lista de Mensagens |
| **`I`** | **[Customizado]** Marca e-mail como **Lido** e pula para o anterior | Lista de Mensagens |
| **`M`** | **[Customizado]** Marca e-mail selecionado como **Lido** | Lista de Mensagens |
| **`U`** | **[Customizado]** Marca e-mail selecionado como **Não Lido** | Lista de Mensagens |
| **`<Espaço>`** | Seleciona/Marca e-mail e passa para o próximo (para ações em lote) | Lista de Mensagens |
| **`v`** | Entra em modo visual (seleção contínua Vim-style) | Lista de Mensagens |
| **`V`** | Limpa a seleção visual ativa | Lista de Mensagens |

---

## 🖥️ Layout e Visualização Dividida (Split View)
Atalhos que dividem a tela no estilo Thunderbird, permitindo ler o conteúdo mantendo a lista de e-mails visível.

| Atalho | Ação |
| :--- | :--- |
| **`ts`** | **[Customizado]** Alterna divisão **Horizontal** (Lista em cima, e-mail embaixo - 15 linhas) |
| **`tS`** | **[Customizado]** Alterna divisão **Vertical** (Lista na esquerda, e-mail na direita - 40 colunas) |

---

## 🔍 Filtros e Buscas Rápidas

| Atalho | Ação |
| :--- | :--- |
| **`fu`** | Filtra a lista mostrando **apenas e-mails não lidos** (*filter unseen*) |
| **`fc`** | Limpa qualquer filtro ativo, voltando a listar todos os e-mails (*filter clear*) |
| **`gn`** | Seleciona e pula para a próxima mensagem não lida (*go next unseen*) |
| **`gp`** | Seleciona e pula para a mensagem não lida anterior (*go prev unseen*) |
| **`/`** | Abre caixa de busca de e-mails (`:search <termo>`) |
| **`\`** | Abre caixa de filtro de e-mails (`:filter <termo>`) |
| **`n`** / **`N`** | Pula para o próximo / anterior resultado da busca ativa |
| **`<Esc>`** | Limpa termos de busca e destaca a visualização comum |

---

## ✉️ Composição e Resposta

| Atalho | Ação |
| :--- | :--- |
| **`C`** ou **`m`** | Escreve uma nova mensagem do zero (`:compose`) |
| **`rr`** | Responde a **todos** os destinatários (`reply -a`) |
| **`rq`** | Responde a **todos**, **citando** o texto do e-mail original (`reply -aq`) |
| **`Rr`** | Responde apenas ao **remetente** (`reply`) |
| **`Rq`** | Responde ao **remetente**, **citando** o texto do e-mail original (`reply -q`) |
| **`d`** | Deleta a mensagem após confirmação |
| **`D`** | Deleta a mensagem imediatamente e sem confirmações |
| **`a`** | Arquiva a mensagem |

---

## 🌐 Ações do E-mail e Anexos

| Atalho | Ação | Contexto |
| :--- | :--- | :--- |
| **`O`** | **[Customizado]** Extrai o e-mail em HTML com imagens Base64 e abre no Chrome | Mensagens / Visualizador |
| **`o`** | Abre o anexo ou link sob o cursor | Visualizador de E-mail |
| **`S`** | Salva o anexo ou parte selecionada do e-mail | Visualizador de E-mail |
| **`q`** | Fecha a visualização do e-mail corrente | Visualizador de E-mail |
| **`<Ctrl+k>`** / **`<Ctrl+j>`** | Navega entre as partes do e-mail (Texto / Anexos / HTML) | Visualizador de E-mail |
