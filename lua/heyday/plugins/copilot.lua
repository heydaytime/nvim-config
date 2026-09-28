return {
  "github/copilot.vim",
  init = function()
    -- must be set before the plugin loads, or it has already mapped <Tab>
    vim.g.copilot_no_tab_map = true
  end,
  config = function()
    vim.keymap.set("i", "<C-g>y", 'copilot#Accept("\\<CR>")', {
      expr = true,
      replace_keycodes = false,
      desc = "Accept Copilot suggestion",
    })
    vim.keymap.set("i", "<C-g>p", "<Plug>(copilot-previous)", { silent = true })
    vim.keymap.set("i", "<C-g>n", "<Plug>(copilot-next)", { silent = true })
    vim.keymap.set("i", "<C-g>l", "<Plug>(copilot-accept-line)", { silent = true })
    vim.keymap.set("i", "<C-g>w", "<Plug>(copilot-accept-word)", { silent = true })
  end,
}
