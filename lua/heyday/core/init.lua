require("heyday.core.options")
require("heyday.core.keymaps")

vim.api.nvim_create_autocmd("TextYankPost", {
  desc = "Highlight when yanking (copying) text",
  group = vim.api.nvim_create_augroup("heyday-highlight-yank", { clear = true }),
  callback = function()
    vim.hl.on_yank()
  end,
})
