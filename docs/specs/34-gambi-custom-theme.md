# Especificação Técnica — Tema Customizado da Gambi para o Forgejo (#34)
> Estética: *Engenharia de Garagem — Feito entre goteiras, rebites e manchas de óleo.*

## 1. Contexto e Motivação
A forja independente `gambi.2lp.in` adota a identidade visual **Engenharia de Garagem / Oficina de Código**: visual industrial de bancada, dark mode asfalto/óleo (`#16161e`, `#1a1b26`), realces em amarelo trator/industrial (`#ffd166`), botões afiados (`border-radius: 1px`), diffs em faixas sólidas, tipografia monospace e sobrescrita de vocabulário para jargões de mecânica e bancada.

O repositório `baquara-infra` atua como **Fonte Única da Verdade (SST)** para todas as stacks do obizero. Toda a árvore de customização do Forgejo deve ser versionada no repositório e replicada para o volume persistente da forja (`/media/hd1/forgejo/custom`).

---

## 2. Estrutura do Diretório de Customização (`custom/`)

A árvore de diretórios versionada em `obizero/stacks/forgejo/custom/` e implantada em `/media/hd1/forgejo/custom/` DEVE seguir rigorosamente a estrutura:

```text
custom/
├── conf/
│   └── app.ini
├── options/
│   └── locale/
│       └── locale_pt-BR.ini
├── public/
│   └── assets/
│       ├── css/
│       │   └── theme-gambi.css
│       └── img/
│           ├── favicon.svg
│           └── logo.svg
└── templates/
    ├── custom/
    │   ├── header.tmpl
    │   └── footer.tmpl
    ├── base/
    │   └── footer_content.tmpl
    └── home.tmpl
```

---

## 3. Requisitos Mandatórios dos Componentes

### 3.1 Configurações Centrais (`custom/conf/app.ini`)
O Forgejo deve registrar o tema padrão e metadados na inicialização:
```ini
APP_NAME = gambi // oficina de código
RUN_MODE = prod

[server]
LANDING_PAGE = explore

[ui]
DEFAULT_THEME = gambi
THEMES = gambi,forgejo-dark
SHOW_USER_EMAIL = false
FEED_MAX_COMMIT_NUM = 30

[ui.meta]
AUTHOR = "gambi core"
DESCRIPTION = "Forge caseira montada com arame, óleo de motor e terminal escuro."
KEYWORDS = "git, forge, gambi, self-hosted"

[markdown]
ENABLE_HARD_LINE_BREAK_IN_COMMENTS = true
```

### 3.2 Identidade Vetorial (SVGs)
1. **Logotipo Navbar (`custom/public/assets/img/logo.svg`)**:
   - Dimensões 280x60 com nós de git interligados por remendo angular estilizado (fita isolante / emenda de arame cruzando a quebra).
   - Tipografia `gambi.` em fonte monospace com ponto amarelo (`#ffd166`).
2. **Favicon (`custom/public/assets/img/favicon.svg`)**:
   - Dimensões 32x32 em alto contraste com branch bifurcado, remendo em diagonal e fundo escuro `#1a1b26`.

### 3.3 Folha de Estilos Industrial (`custom/public/assets/css/theme-gambi.css`)
O tema DEVE declarar no seletor `:root`:
- `--is-dark-theme: true;`
- `--color-body: #16161e;`
- `--color-box-header: #1f2335;`
- `--color-box-body: #1a1b26;`
- `--color-footer: #101014;`
- `--color-nav-bg: #13141c;`
- `--color-secondary: #292e42;`
- `--color-secondary-dark: #1f2335;`
- `--color-border: #3b4261;`
- `--color-primary: #ffd166;` (Amarelo industrial/atenção de alta luminosidade)
- `--color-primary-contrast: #1a1b26;`
- `--color-primary-dark-1: #e0b852;`
- `--color-primary-dark-2: #c49f3e;`
- `--color-green: #3fb950;` (Sucesso / esteiras verdes de alta visibilidade)
- `--color-red: #f85149;` (Falha / quebra / esteiras vermelhas de alta visibilidade)
- `--color-orange: #ff9e64;`
- `--color-blue: #7aa2f7;`
- `--color-yellow: #ffd166;`
- `--color-thin-green: var(--color-green);`
- `--color-thin-red: var(--color-red);`
- `--color-thin-yellow: var(--color-primary);`
- `--color-thin-orange: var(--color-orange);`
- Tipografia com `--fonts-monospace`.
- Modificadores de interface: botões, inputs, cards e menus com `border-radius: 1px !important;`.
- Indicadores de diff com fundos sólidos `.lines-num-old (#3f2228)` e `.lines-num-new (#22372e)`.
- Navbar com borda inferior de 2px sólida em `#ffd166`.
- Marcadores de Ação e Status Semânticos (Semáforo de Oficina):
  - Verde (`#3fb950`): `.ui.green.label`, `.ui.positive.label`, `.ui.green.button`, `.ui.positive.button` (Sucesso, Aberto, Aprovar, Merge).
  - Amarelo (`#ffd166` / `#ff9e64`): `.ui.yellow.label`, `.ui.orange.label`, `.ui.warning.label`, `.ui.yellow.button`, `.ui.warning.button` (Pendente, Alerta, Rebase).
  - Vermelho (`#f85149`): `.ui.red.label`, `.ui.negative.label`, `.ui.red.button`, `.ui.negative.button` (Falha, Fechado, Cancelar, Rejeitar).
  - Rótulos neutros: manter estilo industrial discreto (`--color-box-header`) sem suprimir classes semânticas.
- Ícones de Status de Esteiras / CI (`DashboardRepoList` e listas de commits):
  - `.text.green`, `.commit-status.text.green`, `svg.commit-status.text.green`: Verde (`#3fb950`).
  - `.text.red`, `.commit-status.text.red`, `svg.commit-status.text.red`: Vermelho (`#f85149`).
  - `.text.yellow`, `.commit-status.text.yellow`, `svg.commit-status.text.yellow`: Amarelo (`#ffd166`).
  - `.text.grey`, `.commit-status.text.grey`, `svg.commit-status.text.grey`: Cinza (`var(--color-text-light)`).
  - Forçar `opacity: 1 !important` e renderização límpida em `svg.commit-status` e `.commit-status`.

### 3.4 Injeção em Cabeçalho e Bypass de Cache Estático
Devido ao cabeçalho `Cache-Control: private, max-age=21600` nos arquivos CSS estáticos servidos pelo Forgejo, o arquivo `custom/templates/custom/header.tmpl` DEVE incorporar as regras críticas de semáforo e commit status dentro de sua tag `<style>`, garantindo entrega direta em HTML sem dependência do ciclo de expiração de cache dos navegadores.

### 3.4 Vocabulário e Termos de Oficina (`custom/options/locale/locale_pt-BR.ini`)
Substituir nomenclaturas de software SaaS por analogias mecânicas e de oficina:
- Issues -> Enguiços
- Pull Requests -> Remendos Propostos
- Commits -> Soldas
- Diffs -> Desgastes
- Merge -> Efetuar Solda Definitiva
- Rebase -> Rebase & Marretar
- Tags -> Marcações de Peça
- Branches -> Ramificações

### 3.5 Templates da Interface
1. **`custom/templates/custom/header.tmpl`**: injeção do favicon SVG e estilo monospace global.
2. **`custom/templates/custom/footer.tmpl`**: injeção adicional para scripts de fechamento.
3. **`custom/templates/base/footer_content.tmpl`**: rodapé técnico ("gambi // est. 2024 | Status: Segurando na marreta e no arame").
4. **`custom/templates/home.tmpl`**: tela inicial com painel de entrada de garagem, regras da bancada e aviso de perigo / alta tensão.

---

## 4. Critérios de Aceite e Verificação
1. O script `tests/infra/test_forgejo_gambi_theme.sh` deve auditar a existência de todos os arquivos descritos na árvore `custom/`.
2. As variáveis CSS canônicas da nova paleta de oficina devem estar presentes e balanceadas.
3. Os marcadores de ação e botões semânticos devem seguir rigorosamente o padrão de semáforo (verde, amarelo e vermelho).
4. O rodapé técnico deve declarar fundação em 2024 (`est. 2024`).
5. Os arquivos vetoriais `logo.svg` e `favicon.svg` devem ser válidos e conter elementos gráficos requeridos.
6. O `locale_pt-BR.ini` deve conter todas as chaves essenciais de vocabulário de oficina.
7. Os templates devem possuir marcação válida do Go Template / Forgejo.
8. A stack do Forgejo em execução no host deve ser atualizada com os novos arquivos sem perda de credenciais ou dados existentes.
