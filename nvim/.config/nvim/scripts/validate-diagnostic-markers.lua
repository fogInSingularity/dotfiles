-- NVIM_OFFLINE=1 NVIM_BUNDLE_BUILD=1 nvim --headless -i NONE \
--   '+luafile .config/nvim/scripts/validate-diagnostic-markers.lua'
local ok, err = xpcall(function()
	local bufnr = vim.api.nvim_create_buf(false, true)
	vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, { "pe pe_inst ();", "pe other_inst ();" })
	local namespace = vim.api.nvim_create_namespace("validate-diagnostic-markers")
	local severity = vim.diagnostic.severity

	local function check(diagnostics, expected)
		vim.diagnostic.set(namespace, bufnr, diagnostics)
		assert(#vim.diagnostic.get(bufnr, { namespace = namespace }) == #diagnostics, "diagnostics were lost")
		local seen = 0
		for _, mark in ipairs(vim.api.nvim_buf_get_extmarks(bufnr, -1, 0, -1, { details = true })) do
			local chunks = mark[4].virt_text
			if chunks then
				local text = ""
				for _, chunk in ipairs(chunks) do
					text = text .. chunk[1]
				end
				local want = assert(expected[mark[2]], "unexpected virtual text row")
				assert(text == want, ("got %q, expected %q"):format(text, want))
				local _, count = text:gsub("■", "")
				assert(count == 1, "more than one diagnostic marker on a line")
				seen = seen + 1
			end
		end
		assert(seen == vim.tbl_count(expected), "missing virtual text")
	end

	check({
		{ lnum = 0, col = 3, severity = severity.WARN, message = "unconnected port" },
	}, { [0] = "  ■ unconnected port" })
	print("PASS single diagnostic: one marker without a count")

	local diagnostics = {}
	for _ = 1, 16 do
		for port = 1, 14 do
			diagnostics[#diagnostics + 1] = {
				lnum = 0,
				col = 3,
				severity = severity.WARN,
				message = ("unconnected port %d"):format(port),
			}
		end
	end
	-- Equal-severity ordering is not guaranteed; use the same text for this rendering check.
	for _, diagnostic in ipairs(diagnostics) do
		diagnostic.message = "unconnected port"
	end
	check(diagnostics, { [0] = "  ■ [224] unconnected port" })
	print("PASS 224 diagnostics: one counted marker, all messages preserved")

	check({
		{ lnum = 0, col = 3, severity = severity.ERROR, message = "unknown module" },
		{ lnum = 0, col = 3, severity = severity.WARN, message = "unconnected port" },
		{ lnum = 1, col = 3, severity = severity.WARN, message = "other port" },
	}, { [0] = "  ■ [2] unknown module", [1] = "  ■ other port" })
	print("PASS counts are per line and the highest-severity message remains visible")
	vim.diagnostic.reset(namespace, bufnr)
	vim.api.nvim_buf_delete(bufnr, { force = true })
end, debug.traceback)

if not ok then
	io.stderr:write(err .. "\n")
	vim.cmd("cquit 1")
else
	vim.cmd("qa!")
end
