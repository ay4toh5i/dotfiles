return {
  'petertriho/nvim-scrollbar',
  event = "VeryLazy",
  config = function()
    require('scrollbar').setup({
      exclude = { filetypes = { NvimTree = true } },
      providers = {
        gitsigns = true,
      },
    })
  end,
  dependencies = {
    'lewis6991/gitsigns.nvim',
  },
}
