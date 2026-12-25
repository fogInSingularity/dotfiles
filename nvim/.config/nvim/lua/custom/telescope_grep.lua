local M = {}

local function open(kind, options)
	local builtin = require("telescope.builtin")
	local actions = require("telescope.actions")
	local action_state = require("telescope.actions.state")
	local opts = vim.deepcopy(options or {})
	opts.cwd = opts.cwd or vim.uv.cwd()
	-- Capture this before entering the prompt: toggling must not grep the word
	-- under the cursor in Telescope instead of the original source word.
	if kind == "grep_string" and opts.search == nil then
		opts.search = vim.fn.expand("<cword>")
	end
	local title = opts.prompt_title
		or (kind == "grep_string" and ("Find Word (" .. tostring(opts.search):gsub("\n", "\\n") .. ")") or "Live Grep")
	local additional_args = opts.additional_args
	local attach_mappings = opts.attach_mappings
	local include_ignored = false -- Each new search starts with normal ignore rules.

	local launch
	launch = function()
		local current_opts = vim.deepcopy(opts)
		current_opts.prompt_title = title .. " [ignored: " .. (include_ignored and "ON" or "OFF") .. "]  Ctrl-g"
		current_opts.additional_args = function(picker_opts)
			local args = type(additional_args) == "function" and additional_args(picker_opts) or additional_args
			args = vim.deepcopy(args or {})
			if include_ignored then
				vim.list_extend(args, { "--no-ignore", "--hidden" })
			end
			-- Even the expanded search must not scan Git's internal object database.
			table.insert(args, "--glob=!.git")
			return args
		end
		current_opts.attach_mappings = function(prompt_bufnr, map)
			local keep_defaults = true
			if attach_mappings then
				keep_defaults = attach_mappings(prompt_bufnr, map)
			end
			local toggle = function()
				local picker = action_state.get_current_picker(prompt_bufnr)
				opts.default_text = action_state.get_current_line()
				opts.cwd = picker.cwd
				opts.initial_mode = vim.fn.mode():sub(1, 1) == "i" and "insert" or "normal"
				include_ignored = not include_ignored
				actions.close(prompt_bufnr)
				-- Recreate the finder through Telescope's public API so both live
				-- grep and fixed-word searches use the updated ripgrep arguments.
				vim.schedule(launch)
			end
			for _, mode in ipairs({ "i", "n" }) do
				map(mode, "<C-g>", toggle, { desc = "Toggle ignored and hidden files" })
			end
			return keep_defaults
		end
		builtin[kind](current_opts)
	end
	launch()
end

function M.live_grep(opts)
	open("live_grep", opts)
end

function M.grep_string(opts)
	open("grep_string", opts)
end

return M
