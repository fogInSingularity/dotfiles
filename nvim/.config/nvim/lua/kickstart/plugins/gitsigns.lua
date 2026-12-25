-- Adds git related signs to the gutter, as well as utilities for managing changes
-- NOTE: gitsigns is already included in init.lua but contains only the base
-- config. This will add also the recommended keymaps.

return {
  {
    'lewis6991/gitsigns.nvim',
    config = function(_, opts)
      require('gitsigns').setup(opts)

      local api = vim.api
      local group = api.nvim_create_augroup('GitsignsBlameNoBlockHighlight', { clear = true })
      local ns = api.nvim_create_namespace('gitsigns_blame_win_hl')

      api.nvim_create_autocmd('FileType', {
        group = group,
        pattern = 'gitsigns-blame',
        callback = function(event)
          -- Gitsigns opens the blame split next to the original window.
          local source_win = vim.fn.win_getid(vim.fn.winnr('#'))
          if not api.nvim_win_is_valid(source_win) then
            return
          end
          local source_buf = api.nvim_win_get_buf(source_win)

          local function clear_block_highlight()
            for _, bufnr in ipairs({ source_buf, event.buf }) do
              if api.nvim_buf_is_valid(bufnr) then
                for _, mark in ipairs(api.nvim_buf_get_extmarks(bufnr, ns, 0, -1, { details = true })) do
                  local hl = mark[4].hl_group
                  if hl == 'CursorLine' or hl == '@markup.strong' then
                    api.nvim_buf_del_extmark(bufnr, ns, mark[1])
                  end
                end
              end
            end
          end

          -- The pinned Gitsigns has no switch for commit-wide highlighting.
          -- Run after its CursorMoved handler, preserving commit-message virtual lines.
          vim.schedule(function()
            if not api.nvim_buf_is_valid(event.buf) then
              return
            end
            api.nvim_create_autocmd('CursorMoved', {
              group = group,
              buffer = event.buf,
              callback = clear_block_highlight,
            })
            clear_block_highlight()
          end)
        end,
      })
    end,
    opts = {
      current_line_blame = true,
      current_line_blame_opts = { delay = 0 },
      current_line_blame_formatter = ' <abbrev_sha> <author>, <author_time:%R> - <summary> ',
      on_attach = function(bufnr)
        local gitsigns = require 'gitsigns'

        local function map(mode, l, r, opts)
          opts = opts or {}
          opts.buffer = bufnr
          vim.keymap.set(mode, l, r, opts)
        end

        -- Navigation
        map('n', ']c', function()
          if vim.wo.diff then
            vim.cmd.normal { ']c', bang = true }
          else
            gitsigns.nav_hunk 'next'
          end
        end, { desc = 'Jump to next git [c]hange' })

        map('n', '[c', function()
          if vim.wo.diff then
            vim.cmd.normal { '[c', bang = true }
          else
            gitsigns.nav_hunk 'prev'
          end
        end, { desc = 'Jump to previous git [c]hange' })

        -- Actions
        -- visual mode
        map('v', '<leader>hs', function()
          gitsigns.stage_hunk { vim.fn.line '.', vim.fn.line 'v' }
        end, { desc = 'git [s]tage hunk' })
        map('v', '<leader>hr', function()
          gitsigns.reset_hunk { vim.fn.line '.', vim.fn.line 'v' }
        end, { desc = 'git [r]eset hunk' })
        -- normal mode
        map('n', '<leader>hs', gitsigns.stage_hunk, { desc = 'git [s]tage hunk' })
        map('n', '<leader>hr', gitsigns.reset_hunk, { desc = 'git [r]eset hunk' })
        map('n', '<leader>hS', gitsigns.stage_buffer, { desc = 'git [S]tage buffer' })
        map('n', '<leader>hu', gitsigns.stage_hunk, { desc = 'git [u]ndo stage hunk' })
        map('n', '<leader>hR', gitsigns.reset_buffer, { desc = 'git [R]eset buffer' })
        map('n', '<leader>hp', gitsigns.preview_hunk, { desc = 'git [p]review hunk' })
        map('n', '<leader>hb', gitsigns.blame_line, { desc = 'git [b]lame line' })
        map('n', '<leader>hd', gitsigns.diffthis, { desc = 'git [d]iff against index' })
        map('n', '<leader>hD', function()
          gitsigns.diffthis '@'
        end, { desc = 'git [D]iff against last commit' })
        -- Toggles
        map('n', '<leader>tb', gitsigns.toggle_current_line_blame, { desc = '[T]oggle git show [b]lame line' })
        map('n', '<leader>tD', gitsigns.preview_hunk_inline, { desc = '[T]oggle git show [D]eleted' })
      end,
    },
  },
}
