# Especificação Técnica — Ticket #86: Diferenciar Tela Bloqueada de Tela Desligada no i3lock

- **Ticket:** [#86](https://gambi.2lp.in/lumen/tulipa-infra/issues/86)
- **Branch:** `fix/86-diferenciar-tela-bloqueada-de-tela-desligada-no-i3lock`
- **Norma:** GOST 1.5.0 (DD-TDD)
- **Status:** Fase 9 (Concluído)
- **Responsáveis:** Lumen Pink & Antigravity

---

## 1. Contexto e Motivação

No ecossistema de workstation Debian/i3wm, o atalho de bloqueio de sessão (`$mod+Shift+l`) invocava o `i3lock` com o argumento `-c 000000` (preto absoluto sólido).

Quando a sessão era bloqueada:
1. O painel exibia pixels 100% pretos, indistinguíveis de uma tela sem sinal, monitor desligado ou falha de reativação de hardware da GPU Intel (eDP-1).
2. O `i3lock` assumia captura exclusiva de teclado via `XGrabKeyboard`, impedindo o gerenciador de janelas `i3wm` de receber quaisquer atalhos, incluindo o atalho de recuperação física do display (`$mod+Shift+d`, que executa `fix_display.sh`).
3. Ao tentar restaurar o display via atalho ou ao observar a tela escura sem cursor, o operador presumia falha no subsistema gráfico, quando o sistema estava apenas aguardando a senha de desbloqueio.

Para a Natasha, manter essa ambiguidade geraria falso diagnóstico de pane de hardware de vídeo a cada bloqueio involuntário ou esquecido.

---

## 2. Árvore de Decisão e Alternativas

- **Alternativa A (Descartada):** Manter `-c 000000` e adicionar notificação sonora de tela travada.
  - *Motivo do descarte:* Ambientes silenciosos tornam bipes inconvenientes e não resolvem a ambiguidade visual de quem olha para o monitor.
- **Alternativa B (Descartada):** Utilizar `betterlockscreen` com blur dinâmico de tela.
  - *Motivo do descarte:* Introduz dependências pesadas (`imagemagick`, `xdpyinfo`, `feh`), tempos lentos de geração de cache e potenciais falhas de renderização em placas integradas antigas.
- **Alternativa C (Escolhida):** Configurar `i3lock -c 1e1e2e -e`.
  - *Por que:*
    - Fundo `#1e1e2e` (Catppuccin Mocha Base / tom escuro azulado): preserva o conforto visual e o baixo consumo sem gerar a ilusão de tela desligada, mantendo coerência com o fundo padrão (`xsetroot -solid "#1e1e2e"` em `config.local`).
    - Flag `-e` (`--ignore-empty-password`): evita que toques involuntários na tecla Enter travem o PAM com rejeições de senha vazia.
    - Exibe claramente o anel indicador de autenticação central do `i3lock` a qualquer interação.

---

## 3. Requisitos Técnicos

### 3.1 Configuração do i3wm
- **Arquivo de Origem:** [`installers/client/debian/configs/i3_config`](file:///home/lumen/src/tulipa-infra/installers/client/debian/configs/i3_config)
- **Linha de Bloqueio:**
  - Substituir:
    ```i3config
    bindsym $mod+Shift+l exec --no-startup-id i3lock -c 000000
    ```
  - Por:
    ```i3config
    bindsym $mod+Shift+l exec --no-startup-id i3lock -c 1e1e2e -e
    ```

### 3.2 Documentação e Cheat Sheet
- **Arquivo:** [`installers/client/common/docs/cheat_sheets/i3wm.md`](file:///home/lumen/src/tulipa-infra/installers/client/common/docs/cheat_sheets/i3wm.md)
  - Atualizar a descrição da linha de `$mod + Shift + l` para explicitar o fundo `#1e1e2e` e indicador em vez de fundo preto sólido.

### 3.3 Suíte de Testes
- **Arquivo:** [`tests/client/test_workstation_installer.sh`](file:///home/lumen/src/tulipa-infra/tests/client/test_workstation_installer.sh)
  - Adicionar asserção explícita validando que `i3_config` utiliza `i3lock -c 1e1e2e -e` e proíbe `-c 000000`.
  - Incluir mutante hermético garantindo que o teste falhe se `-c 000000` regressar.

### 3.4 Sincronização em Produção
- Aplicar a mesma configuração no host atual em `~/.config/i3/config` e recarregar a sessão do i3 via `i3-msg reload`.

---

## 4. Matriz de Rastreabilidade DD-TDD

| Requisito | Arquivo Afetado | Teste Automatizado |
| :--- | :--- | :--- |
| Configuração segura do i3lock | `installers/client/debian/configs/i3_config` | `tests/client/test_workstation_installer.sh` |
| Documentação de atalhos | `installers/client/common/docs/cheat_sheets/i3wm.md` | Inspeção visual |
| Mutação e integridade | `tests/client/test_workstation_installer.sh` | Mutante de regressão sintética |

---

## 5. Laudo de Resolução (Fase 9)

- **[Summary]:** Diferenciação visual imediata entre sessão bloqueada e display desligado/travado.
- **[Solution]:** Substituição de `i3lock -c 000000` por `i3lock -c 1e1e2e -e`, mantendo coerência com a paleta do host e prevenindo falso diagnóstico de falha de vídeo da GPU Intel.
- **[Validation]:** Testes herméticos em `tests/client/test_workstation_installer.sh` executados com sucesso (status GREEN e 3 mutantes eliminados). Sincronização aplicada no host ativo e i3 recarregado sem interrupção.
