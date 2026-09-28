return {
  "ThePrimeagen/harpoon",
  branch = "harpoon2",
  dependencies = { "nvim-lua/plenary.nvim" },
  config = function()
    local harpoon = require("harpoon")
    harpoon:setup()

    vim.keymap.set("n", "<leader>ha", function()
      harpoon:list():add()
    end, { desc = "Add file to harpoon" })
    vim.keymap.set("n", "<leader>hw", function()
      harpoon.ui:toggle_quick_menu(harpoon:list())
    end, { desc = "Open harpoon menu" })
    vim.keymap.set("n", "<leader>hc", function()
      harpoon:list():clear()
    end, { desc = "Clear all harpoon marks" })
    vim.keymap.set("n", "<leader>hp", function()
      harpoon:list():prev()
    end, { desc = "Go to previous harpoon file" })
    vim.keymap.set("n", "<leader>hn", function()
      harpoon:list():next()
    end, { desc = "Go to next harpoon file" })

    -- Slot N is reachable from the digit row and from the matching key on the
    -- symbol layer of my (non-standard) keyboard layout.
    local digits = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0" }
    local symbols = { "!", "[", "{", "(", "%", "*", "&", ")", "]", "}" }
    for slot = 1, 10 do
      local function select()
        harpoon:list():select(slot)
      end
      local desc = "Go to harpoon file " .. slot
      vim.keymap.set("n", "<leader>" .. digits[slot], select, { desc = desc })
      vim.keymap.set("n", "<leader>" .. symbols[slot], select, { desc = desc })
    end
  end,
}
