return {
  'sindrets/diffview.nvim',
  cmd = {
    'DiffviewOpen',
    'DiffviewClose',
    'DiffviewFileHistory',
    'DiffviewToggleFiles',
    'DiffviewFocusFiles',
    'DiffviewRefresh',
  },
  dependencies = {
    { 'nvim-tree/nvim-web-devicons', enabled = vim.g.have_nerd_font },
  },
  keys = {
    { '<leader>gd', '<cmd>DiffviewOpen<CR>', desc = 'Git [d]iff view' },
    { '<leader>gq', '<cmd>DiffviewClose<CR>', desc = 'Git diff view [q]uit' },
    { '<leader>gh', '<cmd>DiffviewFileHistory %<CR>', desc = 'Git file [h]istory' },
    { '<leader>gH', '<cmd>DiffviewFileHistory<CR>', desc = 'Git repository [H]istory' },
    { '<leader>gh', ':DiffviewFileHistory<CR>', mode = 'x', desc = 'Git selection [h]istory' },
  },
  opts = {
    use_icons = vim.g.have_nerd_font,
    -- Keep indentation without expand/collapse markers.
    signs = {
      fold_closed = '',
      fold_open = '',
      done = '✓',
    },
    file_panel = {
      listing_style = 'tree',
      win_config = {
        position = 'left',
        width = 45,
      },
    },
    view = {
      default = {
        layout = 'diff2_horizontal',
        winbar_info = true,
      },
      file_history = {
        layout = 'diff2_horizontal',
        winbar_info = true,
      },
    },
  },
}
