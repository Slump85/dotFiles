return {
  {
    "lewis6991/gitsigns.nvim",
    config = function()
      local icons = require("core.icons")

      -- setup gitsigns
      require("gitsigns").setup({
        signs = {
          add          = { text = '┃' },
          change       = { text = '┃' },
          delete       = { text = '_' },
          topdelete    = { text = '‾' },
          changedelete = { text = '~' },
          untracked    = { text = '┆' },
        },
        signs_staged = {
          add          = { text = '┃' },
          change       = { text = '┃' },
          delete       = { text = '_' },
          topdelete    = { text = '‾' },
          changedelete = { text = '~' },
          untracked    = { text = '┆' },
        },
        signs_staged_enable = true,
        signcolumn = true,  -- Toggle with `:Gitsigns toggle_signs`
        numhl      = false, -- Toggle with `:Gitsigns toggle_numhl`
        linehl     = false, -- Toggle with `:Gitsigns toggle_linehl`
        word_diff  = false, -- Toggle with `:Gitsigns toggle_word_diff`
        watch_gitdir = {
          follow_files = true
        },
        auto_attach = true,
        attach_to_untracked = true,
        current_line_blame = false, -- Toggle with `:Gitsigns toggle_current_line_blame`
        current_line_blame_opts = {
          virt_text = true,
          virt_text_pos = 'eol', -- 'eol' | 'overlay' | 'right_align'
          delay = 1000,
          ignore_whitespace = false,
          virt_text_priority = 100,
          use_focus = true,
        },
        current_line_blame_formatter = "<author>, <author_time:%Y-%m-%d> - <summary>",
        sign_priority = 6,
        update_debounce = 200,
        status_formatter = nil,
        max_file_length = 40000,
        preview_config = {
          border = "rounded",
          style = "minimal",
          relative = "cursor",
          row = 0,
          col = 1,
        },
      })

      -- Set a vim motion to <Space> + g + h to preview changes to the file under the cursor in normal mode
      vim.keymap.set("n", "<leader>gh", ":Gitsigns preview_hunk<CR>", { desc = "[G]it Preview [H]unk" })
    end,
  },
  {
    "tpope/vim-fugitive",
    config = function()
      -- Set a vim motion to <Space> + g + b to view the most recent contributers to the file
      vim.keymap.set("n", "<leader>gb", ":Git blame<cr>", { desc = "[G]it [B]lame" })
      -- Set a vim motion to <Space> + g + <Shift>A to all files changed to the staging area
      vim.keymap.set("n", "<leader>gA", ":Git add .<cr>", { desc = "[G]it Add [A]ll" })
      -- Set a vim motion to <Space> + g + a to add the current file and changes to the staging area
      vim.keymap.set("n", "<leader>ga", "Git add", { desc = "[G]it [A]dd" })
      -- Set a vim motion to <Space> + g + c to commit the current chages
      vim.keymap.set("n", "<leader>gc", ":Git commit", { desc = "[G]it [C]ommit" })
      -- Set a vim motion to <Space> + g + p to push the commited changes to the remote repository
      vim.keymap.set("n", "<leader>gp", "Git push", { desc = "[G]it [P]ush" })
    end,
  },
}
