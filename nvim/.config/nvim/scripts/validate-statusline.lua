-- Run with the normal config:
-- NVIM_OFFLINE=1 NVIM_BUNDLE_BUILD=1 nvim --headless -i NONE \
--   '+luafile .config/nvim/scripts/validate-statusline.lua'
local function contains(text, part)
	assert(text:find(part, 1, true), ("missing %q in %q"):format(part, text))
end

local function absent(text, part)
	assert(not text:find(part, 1, true), ("unexpected %q in %q"):format(part, text))
end

local function render(width)
	return vim.api.nvim_eval_statusline(vim.o.statusline, {
		winid = vim.api.nvim_get_current_win(),
		maxwidth = width or vim.o.columns,
		highlights = true,
	})
end

local function highlighted_text(result, group)
	for i, highlight in ipairs(result.highlights) do
		if highlight.group == group then
			local next_highlight = result.highlights[i + 1]
			return result.str:sub(highlight.start + 1, next_highlight and next_highlight.start or #result.str)
		end
	end
end

local function buffer(name, filetype, git)
	local bufnr = vim.api.nvim_create_buf(true, false)
	vim.api.nvim_set_current_buf(bufnr)
	vim.api.nvim_buf_set_name(bufnr, name)
	vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, vim.fn["repeat"]({ "0123456789" }, 50))
	vim.cmd("noautocmd setfiletype " .. filetype)
	vim.b.gitsigns_status_dict = git
	vim.api.nvim_win_set_cursor(0, { 42, 7 })
	return bufnr
end

local ok, err = xpcall(function()
	assert(vim.o.laststatus == 3, "statusline must be global")
	assert(not require("mini.statusline").config.use_icons)
	local root = vim.fn.tempname()
	local git = { root = root, head = "main", added = 12, changed = 3, removed = 2 }
	local first_buf = buffer(root .. "/rtl/core/top.sv", "systemverilog", git)
	local result = render(100)
	assert(result.str:gsub(" +", " ") == " NORMAL main +12 ~3 -2 rtl/core/top.sv [+] systemverilog 42:8 ", result.str)
	absent(result.str, "|")
	assert(highlighted_text(result, "MiniStatuslineModeNormal") == " NORMAL ")
	assert(highlighted_text(result, "StatuslineBranch") == " main ")
	assert(highlighted_text(result, "StatuslinePath") == "rtl/core/")
	assert(highlighted_text(result, "StatuslineFilename") == "top.sv")
	assert(highlighted_text(result, "StatuslineModified") == " [+]")
	assert(highlighted_text(result, "StatuslineFiletype") == " systemverilog ")
	assert(highlighted_text(result, "StatuslineLocation") == " 42:8 ")
	for _, name in ipairs({ "StatuslineGitAdded", "StatuslineGitChanged", "StatuslineGitRemoved" }) do
		local found = false
		for _, highlight in ipairs(result.highlights) do
			found = found or highlight.group == name
		end
		assert(found, "missing color: " .. name)
	end
	print("PASS layout: padded color blocks, dim path, bold filename, colored Git counts")

	vim.b.gitsigns_status_dict = { root = root, head = "main", added = 0, changed = 0, removed = 0 }
	vim.bo.modified = false
	result = render(100)
	assert(result.str:gsub(" +", " ") == " NORMAL main rtl/core/top.sv systemverilog 42:8 ", result.str)
	vim.b.gitsigns_status_dict = nil
	vim.b.gitsigns_head = nil
	result = render(120)
	absent(result.str, "main")
	absent(result.str, "[+]")
	contains(result.str, "top.sv")
	print("PASS clean files and buffers outside Git: no empty Git sections")

	vim.b.gitsigns_status_dict = git
	vim.api.nvim_buf_set_name(0, root .. "/" .. string.rep("long_directory/", 20) .. "top.sv")
	vim.bo.modified = true
	result = render(80)
	contains(result.str, "top.sv [+]")
	contains(result.str, "<")
	contains(result.str:gsub(" +", " "), "systemverilog 42:8")
	assert(result.width == 80)
	print("PASS long paths: left truncation preserves filename and right-hand fields")

	vim.api.nvim_buf_set_name(0, root .. "/rtl/100%{1+1}.sv")
	vim.b.gitsigns_status_dict = { root = root, head = "fix%{1+1}" }
	result = render(120)
	contains(result.str, "fix%{1+1}")
	contains(result.str, "100%{1+1}.sv")
	absent(result.str, "1002.sv")
	vim.api.nvim_buf_set_name(0, root .. "/rtl/ядро.sv")
	vim.b.gitsigns_status_dict = { root = root, head = string.rep("ветка", 10) }
	result = render(100)
	contains(result.str, "ядро.sv")
	contains(result.str, "...")
	print("PASS literal percent signs, Unicode filenames, long branches")

	local first_win = vim.api.nvim_get_current_win()
	vim.cmd.vsplit()
	local second_win = vim.api.nvim_get_current_win()
	buffer(root .. "/constraints/top.xdc", "xdc", { root = root, head = "constraints", changed = 2 })
	result = render(120)
	contains(result.str:gsub(" +", " "), "constraints ~2 constraints/top.xdc")
	contains(result.str:gsub(" +", " "), "xdc 42:8")
	vim.api.nvim_set_current_win(first_win)
	assert(vim.api.nvim_get_current_buf() == first_buf)
	contains(render(120).str, "ядро.sv")
	absent(render(120).str, "top.xdc")
	vim.api.nvim_set_current_win(second_win)
	contains(render(120).str, "top.xdc")
	print("PASS split focus: path, Git, filetype and position follow the active buffer")

	-- Exercise compact layouts without resizing the headless terminal itself.
	vim.o.laststatus = 2
	for _, width in ipairs({ 60, 45, 30 }) do
		vim.api.nvim_win_set_width(second_win, width)
		result = render(vim.api.nvim_win_get_width(second_win))
		contains(result.str, "top.xdc")
		contains(result.str, "42:8")
		absent(result.str, "~2")
		if width < 50 then
			absent(result.str, " constraints ")
		end
		if width < 40 then
			absent(result.str, " xdc ")
		end
	end
	vim.o.laststatus = 3
	print("PASS narrow layouts: preserve filename and position first")

	local before = vim.api.nvim_get_hl(0, { name = "StatuslineGitChanged" })
	vim.cmd.colorscheme("tokyonight-night")
	assert(vim.deep_equal(before, vim.api.nvim_get_hl(0, { name = "StatuslineGitChanged" })))
	assert(before.bg == vim.api.nvim_get_hl(0, { name = "StatusLine" }).bg)
	contains(render(120).str:gsub(" +", " "), "constraints ~2")
	for _, name in ipairs({ "StatuslineBranch", "StatuslineFiletype", "StatuslineLocation" }) do
		assert(vim.api.nvim_get_hl(0, { name = name }).bg ~= before.bg)
	end
	print("PASS theme reload: segment colors and baseline background preserved")

	vim.cmd.enew({ bang = true })
	result = render(100)
	contains(result.str, "[No Name]")
	absent(result.str, "constraints")
	absent(result.str, "LSP")
	absent(result.str, "Diag")
	print("All statusline checks passed.")
end, debug.traceback)
if not ok then
	io.stderr:write(err .. "\n")
	vim.cmd("cquit 1")
else
	vim.cmd("qa!")
end
