-- Both HDL filetypes use the systemverilog parser in current nvim-treesitter.
-- IBL only has built-in scopes for the legacy parser named verilog.
local hdl_scopes = {
	"module_declaration",
	"interface_declaration",
	"package_declaration",
	"program_declaration",
	"class_declaration",
	"function_declaration",
	"task_declaration",
	"always_construct",
	"conditional_statement",
	"case_item",
	"loop_statement",
	"loop_generate_construct",
	"seq_block",
	-- Use whole calls, not list_of_arguments: that node excludes the parentheses.
	"subroutine_call",
	"hierarchical_instance",
	"parameter_value_assignment",
	"named_parameter_assignment",
	"named_port_connection",
	"concatenation",
	"multiple_concatenation",
	"constant_concatenation",
	"constant_multiple_concatenation",
	"streaming_concatenation",
	"assignment_pattern",
}

return {
	{
		"lukas-reineke/indent-blankline.nvim",
		priority = 1000,
		main = "ibl",
		event = { "BufReadPost", "BufNewFile" },
		---@module "ibl"
		---@type ibl.config
		opts = {
			indent = {
				highlight = "IblIndent",
			},
			scope = {
				enabled = true,
				show_start = false,
				show_end = false,
				highlight = "IblScope",
				include = {
					node_type = {
						c = { "argument_list", "initializer_list" },
						cpp = { "argument_list", "initializer_list", "template_argument_list" },
						lua = { "arguments", "table_constructor" },
						python = { "argument_list", "list", "dictionary", "set", "tuple" },
						-- IBL has no built-in Tcl scopes; include bodies as well as calls.
						tcl = {
							"procedure",
							"namespace",
							"command",
							"command_substitution",
							"braced_word",
							"braced_word_simple",
							"arguments",
							"expr",
						},
						verilog = hdl_scopes,
						systemverilog = hdl_scopes,
					},
				},
			},
			whitespace = {
				highlight = "IblWhitespace",
				remove_blankline_trail = true,
			},
			exclude = {
				buftypes = { "terminal", "nofile" },
				filetypes = {
					"help",
					"lazy",
					"mason",
					"notify",
					"oil",
					"Trouble",
				},
			},
		},
		config = function(_, opts)
			local ibl = require("ibl")
			ibl.setup(opts)
			local hooks = require("ibl.hooks")
			hooks.register(hooks.type.SCOPE_ACTIVE, function(bufnr)
				-- IBL reads an existing tree. Keep it current even when Treesitter
				-- syntax highlighting is off; unchanged trees are cached by Neovim.
				local ok, parser = pcall(vim.treesitter.get_parser, bufnr)
				if not ok or not parser then
					return false
				end
				local parsed = pcall(parser.parse, parser)
				return parsed
			end)
			ibl.refresh_all()
		end,
	},
}
