local M = {}

-- Names can contain '%' (including valid Git branch names). Do not interpret
-- them as statusline expressions or highlight switches.
local function escape(text)
	return (text:gsub("%%", "%%%%"))
end

local function shorten_branch(branch, width)
	if vim.fn.strdisplaywidth(branch) <= width then
		return branch
	end
	local prefix = vim.fn.strcharpart(branch, 0, width - 3)
	while vim.fn.strdisplaywidth(prefix) > width - 3 do
		prefix = vim.fn.strcharpart(prefix, 0, vim.fn.strchars(prefix) - 1)
	end
	return prefix .. "..."
end

local function file_path(git)
	local name = vim.api.nvim_buf_get_name(0)
	if name == "" then
		return "[No Name]"
	end
	-- Keep virtual-buffer names meaningful; don't treat a URI as a disk path.
	if name:match("^%w+://") then
		return name
	end
	if vim.bo.buftype ~= "" then
		return vim.fn.fnamemodify(name, ":t")
	end
	if git.root and git.root ~= "" then
		local prefix = git.root:gsub("/+$", "") .. "/"
		if name:sub(1, #prefix) == prefix then
			return name:sub(#prefix + 1)
		end
	end
	return vim.fn.fnamemodify(name, ":~:.")
end

function M.render()
	local statusline = require("mini.statusline")
	local width = vim.o.laststatus == 3 and vim.o.columns or vim.api.nvim_win_get_width(0)
	local mode, mode_hl = statusline.section_mode({ trunc_width = 80 })
	-- Read Gitsigns' buffer-local cache; never run Git during a redraw.
	local git = vim.b.gitsigns_status_dict or {}
	local branch = git.head or vim.b.gitsigns_head or ""
	-- Floating color blocks, with padding both inside and outside their backgrounds.
	local parts = { "%#StatusLine# %#" .. mode_hl .. "# " .. mode:upper() .. " %#StatusLine# " }
	if branch ~= "" and width >= 50 then
		table.insert(
			parts,
			"%#StatuslineBranch# " .. escape(shorten_branch(branch, width >= 100 and 32 or 16)) .. " %#StatusLine# "
		)
	end
	-- In a very narrow terminal, keep the filename and position ahead of Git
	-- counters. Global statusline width is the whole terminal, not one split.
	if branch ~= "" and width >= 70 then
		local counts = {}
		for _, item in ipairs({
			{ "added", "+", "StatuslineGitAdded" },
			{ "changed", "~", "StatuslineGitChanged" },
			{ "removed", "-", "StatuslineGitRemoved" },
		}) do
			local count = git[item[1]] or 0
			if count > 0 then
				table.insert(counts, "%#" .. item[3] .. "#" .. item[2] .. count .. "%#StatusLine#")
			end
		end
		if #counts > 0 then
			table.insert(parts, " " .. table.concat(counts, " ") .. " ")
		end
	end
	-- Dim directories, emphasize the filename. Native left truncation preserves
	-- the end of the path; '%' in either part remains literal.
	local path = file_path(git)
	local directory, filename = path:match("^(.-)([^/]+)$")
	table.insert(
		parts,
		" %<%#StatuslinePath#" .. escape(directory or "") .. "%#StatuslineFilename#" .. escape(filename or path)
	)
	if vim.bo.modified then
		table.insert(parts, "%#StatuslineModified# [+]")
	end
	table.insert(parts, "%#StatusLine#%= ")
	if width >= 40 then
		table.insert(
			parts,
			"%#StatuslineFiletype# " .. escape(vim.bo.filetype ~= "" and vim.bo.filetype or "-") .. " %#StatusLine# "
		)
	end
	table.insert(parts, "%#StatuslineLocation# %l:%v %#StatusLine# ")
	return table.concat(parts)
end

function M.setup()
	vim.o.laststatus = 3
	require("mini.statusline").setup({
		use_icons = false,
		content = { active = M.render },
	})
end

return M
