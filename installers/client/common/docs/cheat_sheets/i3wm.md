# 📝 Cola de Atalhos: i3wm (Desktop Minimalista)

Este guia rápido resume os atalhos padrão e customizados para o gerenciador de janelas **i3wm** no PC e no Tablet. A tecla modificadora `$mod` corresponde à tecla **Super** (Windows/Command).

---

## 🚀 Lançadores e Aplicativos Rápidos

| Atalho | Ação | Contexto |
| :--- | :--- | :--- |
| **`$mod + Enter`** | Abre o terminal principal (`st`) | Geral |
| **`$mod + d`** | Abre a Omnibox / Lançador de Apps (`Rofi`) | Geral |
| **`$mod + i`** | **[Customizado]** Foca ou abre o **Google Chrome** | Apenas PC (Run or Raise) |
| **`$mod + c`** | **[Customizado]** Foca ou abre o **Antigravity IDE** | Apenas PC (Run or Raise) |
| **`$mod + m`** | **[Customizado]** Foca ou abre o **Betterbird** | Apenas PC (Run or Raise) |
| **`$mod + n`** | **[Customizado]** Foca ou abre o **Thunar** (Gerenciador gráfico) | Apenas PC (Run or Raise) |
| **`PrintScreen`** | Abre a captura de tela interativa (`Flameshot`) | Apenas PC |

---

## 🦘 Terminais Quake Suspensos (Scratchpad)
Terminais flutuantes de tamanho gigante (95%x95%) que aparecem/desaparecem instantaneamente sem fechar os processos em execução.

| Atalho | Terminal / Aplicação |
| :--- | :--- |
| **`$mod + Escape`** | **[Customizado]** **Terminal Geral** (st flutuante) |
| **`$mod + y`** | **[Customizado]** **Yazi** (Gerenciador de arquivos flutuante) |
| **`$mod + u`** | **[Customizado]** **Aerc** (Cliente de e-mail flutuante) |

---

## 🎛️ Controle de Hardware, Energia e Barra (PC)

| Atalho | Ação |
| :--- | :--- |
| **`$mod + F1`** ou Tecla Mudo | Alterna estado de **Mudo** do áudio (com notificação de ícone `🔇`/`🔊`) |
| **`$mod + F2`** / **`F3`** | **Diminui** / **Aumenta** o volume em 5% |
| **`$mod + F5`** / **`F6`** | **Diminui** / **Aumenta** o brilho físico da tela em 10% |
| **`$mod + F11`** | **[Customizado]** **Esquenta** a cor da tela via Redshift (passos de -500K) |
| **`$mod + F12`** | **[Customizado]** **Clareia/Esfria** a cor da tela via Redshift (passos de +500K) |
| **`Clique Duplo F11/F12`** | **[Customizado]** Reseta a cor da tela para o padrão quente de boot (**3700K**) |
| **`XF86AudioRaiseVolume`** | Tecla de mídia de volume+ do teclado/headset | 
| **`XF86AudioLowerVolume`** | Tecla de mídia de volume- do teclado/headset |
| **`XF86AudioMute`** | Tecla de mudo do teclado/headset |
| **`XF86MonBrightnessUp/Down`** | Teclas de brilho do teclado do notebook |
| **`$mod + Shift + w`** | **[Customizado]** Abre a interface de rede **nmtui** (Wi-Fi) no terminal |
| **`$mod + Shift + u`** | **[Customizado]** Força a sincronização manual de e-mails (`mbsync -a`) |
| **`$mod + Shift + d`** | **[Customizado]** Força recuperação física da tela (`fix_display.sh`) |

---

## 🔒 Segurança e Sessão

| Atalho | Ação |
| :--- | :--- |
| **`$mod + Shift + l`** | **[Customizado]** **Trava a tela** com `i3lock` (fundo contrastante #1e1e2e e indicador) |
| **`$mod + Shift + e`** | Menu de saída para deslogar do i3wm |

---

## 🪟 Gerenciamento de Janelas e Layouts

| Atalho | Ação |
| :--- | :--- |
| **`$mod + h/j/k/l`** ou **`Setas`** | Mudar foco entre janelas (estilo Vim) |
| **`$mod + Shift + h/j/k`** ou **`$mod + Shift + Setas`** | Mover janela atual pela tela |
| **`$mod + a`** | Foca na janela **pai** (container pai no layout) |
| **`$mod + v`** | Prepara próxima divisão de janela na **Vertical** |
| **`$mod + b`** | Prepara próxima divisão de janela na **Horizontal** |
| **`$mod + f`** | Alterna janela atual em modo tela cheia |
| **`$mod + s`** | Muda o layout para modo empilhado (*stacking*) |
| **`$mod + w`** | Muda o layout para modo abas (*tabbed*) |
| **`$mod + e`** | Alterna entre divisões automáticas (*splith/splitv*) |
| **`$mod + Shift + Espaço`** | Alterna janela atual entre flutuante (*floating*) e mosaico |
| **`$mod + Espaço`** | Foca alternadamente entre janela mosaico e flutuante |
| **`$mod + [0-9]`** | Muda para a área de trabalho (Workspace) de 1 a 10 |
| **`$mod + Shift + [0-9]`** | Move a janela focada para a área de trabalho correspondente |

---

## ↔️ Modo de Redimensionamento

Ative com **`$mod + r`**, depois use:

| Tecla | Ação |
| :--- | :--- |
| **`h`** / **`←`** | Encolhe a largura em 10px/10% |
| **`l`** / **`→`** | Expande a largura em 10px/10% |
| **`k`** / **`↑`** | Encolhe a altura em 10px/10% |
| **`j`** / **`↓`** | Expande a altura em 10px/10% |
| **`Enter`** ou **`Escape`** | Sai do modo de redimensionamento |

---

## ⚙️ Controle do i3wm

| Atalho | Ação |
| :--- | :--- |
| **`$mod + Shift + q`** | Fecha imediatamente a janela focada |
| **`$mod + Shift + r`** | Recarrega as configurações do i3wm (aplica alterações sem fechar apps) |
| **`$mod + Shift + e`** | Menu de saída para deslogar do i3wm |

---

## 📱 Termux (Tablet)

| Item | Detalhe |
| :--- | :--- |
| **Barra de teclas extras** | `F1–F12`, `HOME`, `PGUP`, `PGDN`, `END`, `☰` (menu do Termux) |
| Configurado em | `~/.termux/termux.properties` |
| Aplicar mudanças | `termux-reload-settings` ou arrastar menu lateral → *Reload Settings* |
