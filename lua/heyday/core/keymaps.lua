vim.g.mapleader = " "

vim.keymap.set("n", "<C-g>q", function()
  require("heyday.chat").toggle()
end, { desc = "Toggle HDT AI chat" })

vim.keymap.set("x", "<C-g>q", function()
  require("heyday.chat").open_selection()
end, { desc = "Chat about selected code" })

vim.api.nvim_create_user_command("HdtChatModel", function()
  require("heyday.chat").select_model()
end, { desc = "Choose a model from the live HDT AI catalog" })

vim.api.nvim_create_user_command("HdtChatClear", function()
  require("heyday.chat").clear()
end, { desc = "Clear HDT AI chat and conversation context" })

-- Clear highlights on search when pressing <Esc> in normal mode
vim.keymap.set("n", "<Esc>", "<cmd>nohlsearch<CR>")

vim.keymap.set("n", "<leader>q", function()
  vim.diagnostic.open_float({ focus = false })
end, { desc = "Show diagnostics at cursor" })

vim.keymap.set("n", "<leader>th", function()
  vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled())
end, { desc = "[T]oggle Inlay [H]ints" })

vim.keymap.set("n", "<leader>ca", vim.lsp.buf.code_action, { desc = "Code Actions" })
vim.keymap.set("n", "<leader>rn", vim.lsp.buf.rename, { desc = "Smart Rename" })

-- Move selected lines down/up
vim.keymap.set("x", "J", ":m '>+1<CR>gv=gv")
vim.keymap.set("x", "K", ":m '<-2<CR>gv=gv")

-- Paste over a selection without losing the yanked text
vim.keymap.set("x", "<leader>p", [["_dP]])

vim.keymap.set({ "n", "x" }, "<leader>y", [["+y]], { desc = "Yank to system clipboard" })

vim.keymap.set("n", "<leader>M", "mA", { desc = "Set global mark A" })
vim.keymap.set("n", "<leader>m", "`A", { desc = "Jump to global mark A" })
