-- Tecla líder global (Barra de Espaço)
vim.g.mapleader = " "
vim.g.maplocalleader = " "

-- 1. ÁREA DE TRANSFERÊNCIA E RENDERIZAÇÃO MARKDOWN
-- Clipboard integrado com Ctrl+C / Ctrl+V do sistema
vim.opt.clipboard = "unnamedplus"
-- Conceallevel 2: renderiza checkboxes bonitos [ ], links limpos e formatação
vim.opt.conceallevel = 2

-- 2. GERENCIADOR DE PLUGINS (Lazy.nvim)
local lazypath = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
if not vim.loop.fs_stat(lazypath) then
  vim.fn.system({
    "git", "clone", "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git", "--branch=stable", lazypath
  })
end
vim.opt.rtp:prepend(lazypath)

-- 3. PLUGINS E CONFIGURAÇÃO
require("lazy").setup({
  -- Dependência essencial
  { "nvim-lua/plenary.nvim" },
  
  -- Motor de busca (para achar notas e arquivos)
  { "nvim-telescope/telescope.nvim" },
  
  -- Motor de autocompletar
  { "hrsh7th/nvim-cmp" },

  -- O plugin do Obsidian (perfeitamente integrado ao ~/obsidian)
  {
    "epwalsh/obsidian.nvim",
    version = "*",
    lazy = true,
    ft = "markdown", -- Só carrega ao abrir arquivos markdown
    dependencies = {
      "nvim-lua/plenary.nvim",
      "hrsh7th/nvim-cmp",
      "nvim-telescope/telescope.nvim",
    },
    config = function()
      require("obsidian").setup({
        workspaces = {
          {
            name = "jardim",
            path = "~/obsidian",
          },
        },
        notes_subdir = "01_inbox",
        daily_notes = {
          folder = "94_diario",
          date_format = "%Y-%m-%d",
        },
        templates = {
          folder = "98_modelo",
          date_format = "%Y-%m-%d",
          time_format = "%H:%M",
        },
        -- Menu de sugestões automático ao digitar [[
        completion = {
          nvim_cmp = true,
          min_chars = 2,
        },
        ui = {
          enable = true, -- Checkboxes visuais, tags e links destacados
        },
        mappings = {
          -- Seguir link da nota com gf
          ["gf"] = {
            action = function()
              return require("obsidian").util.gf_passthrough()
            end,
            opts = { noremap = false, expr = true, buffer = true },
          },
          -- Marcar / desmarcar checkbox com <leader>ch
          ["<leader>ch"] = {
            action = function()
              return require("obsidian").util.toggle_checkbox()
            end,
            opts = { buffer = true },
          },
        },
      })
    end,
  },

  -- 4. IA LOCAL (Baquara / Ollama GPU - qwen2.5-coder:3b)
  {
    "milanglacier/minuet-ai.nvim",
    dependencies = { "nvim-lua/plenary.nvim" },
    config = function()
      require("minuet").setup({
        notify = false,
        throttle = 1500,
        debounce = 500,
        request_timeout = 15,
        provider = "openai_compatible",
        provider_options = {
          openai_compatible = {
            name = "Ollama",
            model = "qwen2.5-coder:3b",
            end_point = "http://127.0.0.1:11434/v1/chat/completions",
            api_key = "BAQUARA_LOCAL",
            stream = true,
            optional = {
              max_tokens = 256,
              temperature = 0.2,
            },
          },
        },
        virtualtext = {
          auto_trigger_ft = { "*" },
          keymap = {
            accept = "<A-a>",       -- Alt+a: aceita sugestão completa
            accept_line = "<A-l>",  -- Alt+l: aceita uma linha da sugestão
            prev = "<A-[>",         -- Alt+[: sugestão anterior
            next = "<A-]>",         -- Alt+]: próxima sugestão
            dismiss = "<A-e>",      -- Alt+e: dispensar
          },
        },
      })
    end,
  },
})

-- 5. CONFIGURAÇÃO DO AUTOCOMPLETAR (nvim-cmp)
local cmp = require('cmp')
cmp.setup({
  mapping = cmp.mapping.preset.insert({
    ['<CR>'] = cmp.mapping.confirm({ select = true }), -- Confirma com Enter
  }),
})

-- 6. ATALHOS RÁPIDOS PARA O OBSIDIAN (<leader> = Barra de Espaço)
vim.keymap.set("n", "<leader>oo", "<cmd>ObsidianQuickSwitch<cr>", { desc = "Buscar notas no cofre" })
vim.keymap.set("n", "<leader>os", "<cmd>ObsidianSearch<cr>", { desc = "Pesquisar texto no cofre" })
vim.keymap.set("n", "<leader>on", "<cmd>ObsidianNew<cr>", { desc = "Criar nova nota no 01_inbox" })
vim.keymap.set("n", "<leader>ot", "<cmd>ObsidianToday<cr>", { desc = "Abrir diário de hoje" })
vim.keymap.set("n", "<leader>ob", "<cmd>ObsidianBacklinks<cr>", { desc = "Ver backlinks da nota" })
