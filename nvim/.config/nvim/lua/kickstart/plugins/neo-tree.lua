-- Neo-tree is a Neovim plugin to browse the file system
-- https://github.com/nvim-neo-tree/neo-tree.nvim

local fallback_component_configs

if not vim.g.have_nerd_font then
	fallback_component_configs = {
		indent = {
			expander_collapsed = ">",
			expander_expanded = "v",
		},
		icon = {
			folder_closed = "+",
			folder_open = "-",
			folder_empty = ".",
			folder_empty_open = ".",
			default = "*",
			provider = function(icon)
				return icon
			end,
		},
		diagnostics = {
			symbols = {
				hint = "H",
				info = "I",
				warn = "!",
				error = "X",
			},
		},
		git_status = {
			symbols = {
				added = "A",
				deleted = "D",
				modified = "M",
				renamed = "R",
				untracked = "?",
				ignored = "I",
				unstaged = "U",
				staged = "S",
				conflict = "C",
			},
		},
	}
end

return {
	"nvim-neo-tree/neo-tree.nvim",
	version = "*",
	dependencies = {
		"nvim-lua/plenary.nvim",
		"MunifTanjim/nui.nvim",
		{ "nvim-tree/nvim-web-devicons", enabled = vim.g.have_nerd_font },
	},
	lazy = true,
	keys = {
		{ "\\", ":Neotree reveal<CR>", desc = "NeoTree reveal", silent = true },
	},
	opts = {
		enable_git_status = true,
		default_component_configs = fallback_component_configs,
		filesystem = {
			window = {
				mappings = {
					["\\"] = "close_window",
				},
			},
			filtered_items = {
				hide_dotfiles = false,
				hide_gitignored = false,
				hide_ignored = false,
			},
		},
	},
}
