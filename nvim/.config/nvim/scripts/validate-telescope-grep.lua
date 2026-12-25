-- Run with the normal config and ripgrep installed:
-- NVIM_OFFLINE=1 NVIM_BUNDLE_BUILD=1 nvim --headless -i NONE \
--   -c "lua vim.schedule(function() dofile('.config/nvim/scripts/validate-telescope-grep.lua') end)"
local root = vim.fn.tempname()
local needle = "telescope_ignore_toggle_needle"
local actions = require("telescope.actions")
local action_state = require("telescope.actions.state")
local state = require("telescope.state")
local finished = false

local function finish(err)
	finished = true
	for _, bufnr in ipairs(state.get_existing_prompt_bufnrs()) do
		pcall(actions.close, bufnr)
	end
	vim.fn.delete(root, "rf")
	if err then
		io.stderr:write(err .. "\n")
		vim.cmd("cquit 1")
	else
		print("All Telescope grep toggle checks passed.")
		vim.cmd("qa!")
	end
end

local function checked(fn)
	if finished then
		return
	end
	local ok, err = xpcall(fn, debug.traceback)
	if not ok then
		finish(err)
	end
end

local function picker()
	return state.get_status(vim.api.nvim_get_current_buf()).picker
end

local function input(keys)
	vim.api.nvim_input(vim.api.nvim_replace_termcodes(keys, true, false, true))
end

local function wait_for(condition, next_step, label)
	local deadline = vim.uv.now() + 5000
	local function poll()
		checked(function()
			if condition() then
				next_step()
			elseif vim.uv.now() >= deadline then
				error("timeout: " .. label)
			else
				vim.defer_fn(poll, 25)
			end
		end)
	end
	vim.defer_fn(poll, 25)
end

local function results_ready(count, expanded, prompt)
	return function()
		local current = picker()
		return current
			and current.manager
			and current.manager:num_results() == count
			and current.prompt_title:find(expanded and "[ignored: ON]" or "[ignored: OFF]", 1, true)
			and action_state.get_current_line() == prompt
	end
end

local function verify_results()
	local names = {}
	for entry in picker().manager:iter() do
		assert(not entry.filename:match("%.git/"), "Git internals leaked into results")
		names[vim.fn.fnamemodify(entry.filename, ":t")] = true
	end
	assert(names["visible.txt"])
	assert(names["ignored.txt"])
	assert(names[".hidden.txt"])
end

local steps = {}
local function next_step(index)
	return function()
		checked(steps[index])
	end
end

steps[1] = function()
	for _, directory in ipairs({ "build", ".git", "vendor/.git" }) do
		vim.fn.mkdir(root .. "/" .. directory, "p")
	end
	vim.fn.writefile({ "build/" }, root .. "/.gitignore")
	for _, path in ipairs({
		"visible.txt",
		"build/ignored.txt",
		".hidden.txt",
		".git/private.txt",
		"vendor/.git/private.txt",
	}) do
		vim.fn.writefile({ needle }, root .. "/" .. path)
	end
	vim.cmd.edit(vim.fn.fnameescape(root .. "/visible.txt"))
	vim.cmd.lcd(vim.fn.fnameescape(root))
	input("<Space>sg")
	wait_for(function()
		return picker() and vim.fn.mode() == "i"
	end, next_step(2), "live grep opens via Space s g")
end

steps[2] = function()
	input(needle)
	wait_for(results_ready(1, false, needle), next_step(3), "normal search excludes ignored and hidden files")
end

steps[3] = function()
	assert(vim.fn.maparg("<C-g>", "i", false, true).desc:find("Toggle ignored", 1, true))
	assert(vim.fn.maparg("<Tab>", "i", false, true).desc:find("toggle_selection", 1, true))
	print("PASS live grep: default ignore rules; Ctrl-g added, Tab preserved")
	input("<C-g>")
	wait_for(results_ready(3, true, needle), next_step(4), "Insert toggle includes ignored and hidden files")
end

steps[4] = function()
	verify_results()
	assert(vim.fn.mode() == "i")
	print("PASS Insert toggle: query preserved, hidden/ignored included, .git excluded at all depths")
	input("<C-g>")
	wait_for(results_ready(1, false, needle), next_step(5), "toggle back restores ignore rules")
end

steps[5] = function()
	input("<Esc>")
	wait_for(function()
		return picker() and vim.fn.mode() == "n"
	end, next_step(6), "enter Normal mode in prompt")
end

steps[6] = function()
	input("<C-g>")
	wait_for(function()
		return results_ready(3, true, needle)() and vim.fn.mode() == "n"
	end, next_step(7), "Normal toggle preserves query and mode")
end

steps[7] = function()
	print("PASS toggle back and Normal-mode toggle")
	actions.close(picker().prompt_bufnr)
	vim.defer_fn(next_step(8), 50)
end

steps[8] = function()
	vim.api.nvim_win_set_cursor(0, { 1, 0 })
	input("<Space>sw")
	wait_for(results_ready(1, false, ""), function()
		assert(picker().prompt_title:find(needle, 1, true))
		input("txt")
		wait_for(results_ready(1, false, "txt"), next_step(9), "word search fuzzy filter")
	end, "new word search starts with normal ignore rules")
end

steps[9] = function()
	input("<C-g>")
	wait_for(results_ready(3, true, "txt"), function()
		verify_results()
		assert(picker().prompt_title:find(needle, 1, true), "original source word was lost")
		print("PASS word grep: source word and typed fuzzy filter both preserved")
		actions.close(picker().prompt_bufnr)
		vim.defer_fn(function()
			checked(function()
				input("<Space>sr")
				wait_for(results_ready(3, true, "txt"), next_step(10), "resume preserves expanded word grep")
			end)
		end, 50)
	end, "word grep toggle includes ignored files")
end

steps[10] = function()
	input("<C-g>")
	wait_for(results_ready(1, false, "txt"), function()
		print("PASS Telescope resume: expanded mode and toggle remain functional")
		actions.close(picker().prompt_bufnr)
		vim.defer_fn(next_step(11), 50)
	end, "toggle after resume")
end

steps[11] = function()
	local grep = require("custom.telescope_grep")
	vim.fn.mkdir(root .. "/scope/build", "p")
	vim.fn.writefile({ needle }, root .. "/scope/visible.txt")
	vim.fn.writefile({ needle }, root .. "/scope/build/ignored.txt")
	local opts = {
		cwd = root,
		search_dirs = { "scope" },
		default_text = needle,
		additional_args = function()
			return { "--case-sensitive" }
		end,
	}
	grep.live_grep(opts)
	wait_for(results_ready(1, false, needle), function()
		assert(opts.additional_args and opts.search_dirs[1] == "scope", "caller options mutated")
		input("<C-g>")
		wait_for(results_ready(2, true, needle), function()
			for entry in picker().manager:iter() do
				assert(entry.filename:find("scope/", 1, true), "search directory restriction lost")
			end
			print("PASS custom cwd, search directories, default text and additional arguments")
			finish()
		end, "expanded search keeps directory restrictions")
	end, "custom search directory obeys normal ignore rules")
end

checked(steps[1])
