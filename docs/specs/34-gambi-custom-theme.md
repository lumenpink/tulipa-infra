# Especificação Técnica — Tema Customizado da Gambi para o Forgejo (#34)

## 1. Contexto e Motivação
A forja soberana `gambi.2lp.in` adota uma identidade visual alinhada à estética **Trava Zine / GOST**: visual brutalista, dark mode profundo, acentos rosa choque neon (`#ff2a85`), ciano trans (`#00f0ff`), verde zine (`#00ff9d`) e alto contraste. O Forgejo suporta temas customizados a partir de folhas de estilo CSS em `custom/public/assets/css/theme-<name>.css` e declaração na seção `[ui]` do arquivo de configuração `app.ini`.

## 2. Requisitos Mandatórios do Tema

### 2.1 Estrutura e Localização
1. O arquivo de tema DEVE ser versionado no repositório em:
   `obizero/stacks/forgejo/custom/public/assets/css/theme-gambi.css`
2. O arquivo DEVE ser implantado no volume custom do host em:
   `/media/hd1/forgejo/custom/public/assets/css/theme-gambi.css`

### 2.2 Variáveis CSS Canônicas do Forgejo
O tema DEVE declarar suporte ao seletor `:root` e `:root[data-theme="gambi"]`, definindo no mínimo:
- `--is-dark: true;`
- `--color-primary: #ff2a85;` (rosa neon Trava Zine)
- `--color-primary-contrast: #ffffff;`
- `--color-primary-dark-1: #e01b70;`
- `--color-primary-light-1: #ff4d9a;`
- `--color-secondary: #00f0ff;` (ciano)
- `--color-body: #0d0f12;` (preto brutalista)
- `--color-box-body: #16191f;`
- `--color-box-header: #1c2028;`
- `--color-text: #e0e4eb;`
- `--color-text-light: #9aa1b0;`
- `--color-border: #282d37;`
- `--color-green: #00ff9d;`
- `--color-red: #ff3366;`

### 2.3 Registro na Configuração do Forgejo (`app.ini`)
Na seção `[ui]` do `app.ini`:
```ini
[ui]
DEFAULT_THEME = gambi
THEMES = auto,forgejo-auto,forgejo-light,forgejo-dark,gitea-auto,gitea-light,gitea-dark,gambi
```

## 3. Critérios de Aceite e Verificação
1. O script `tests/infra/test_forgejo_gambi_theme.sh` deve auditar a existência do arquivo `theme-gambi.css`, a declaração de todas as variáveis obrigatórias e a ausência de erros de sintaxe CSS.
2. Testes de mutação devem certificar que temas com variáveis primárias ausentes ou cores fora do padrão canônico são rejeitados.
3. A instância ativa do Forgejo deve disponibilizar o tema `gambi` como opção padrão.
