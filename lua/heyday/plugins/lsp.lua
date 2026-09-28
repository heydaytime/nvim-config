-- Server binaries come from Homebrew/npm on PATH (see README).
-- nvim-lspconfig only supplies the default config for each server.
return {
  "neovim/nvim-lspconfig",
  dependencies = { "hrsh7th/cmp-nvim-lsp" },
  config = function()
    vim.diagnostic.config({
      virtual_text = { spacing = 4, prefix = "▎" },
      signs = {
        text = {
          [vim.diagnostic.severity.ERROR] = " ",
          [vim.diagnostic.severity.WARN] = " ",
          [vim.diagnostic.severity.HINT] = "󰠠 ",
          [vim.diagnostic.severity.INFO] = " ",
        },
      },
      severity_sort = true,
      float = { border = "rounded", source = true, header = "", scope = "cursor" },
    })

    vim.lsp.config("*", {
      capabilities = require("cmp_nvim_lsp").default_capabilities(),
    })

    -- Teach lua_ls about the Neovim runtime so editing this config has no `vim` warnings
    vim.lsp.config("lua_ls", {
      settings = {
        Lua = {
          runtime = { version = "LuaJIT" },
          workspace = { checkThirdParty = false, library = { vim.env.VIMRUNTIME } },
          completion = { callSnippet = "Replace" },
        },
      },
    })

    vim.api.nvim_create_autocmd("LspAttach", {
      group = vim.api.nvim_create_augroup("heyday-lsp-attach", { clear = true }),
      callback = function(args)
        local function map(lhs, rhs)
          -- nowait: don't pause for Neovim's built-in gr* maps (grn, gra, ...)
          vim.keymap.set("n", lhs, rhs, { buffer = args.buf, silent = true, nowait = true })
        end
        map("gd", vim.lsp.buf.definition)
        map("gD", vim.lsp.buf.declaration)
        map("gi", vim.lsp.buf.implementation)
        map("gr", vim.lsp.buf.references)
      end,
    })

    vim.lsp.enable({ "clangd", "eslint", "gopls", "lua_ls", "marksman", "pyright", "tsc" })
  end,
}
