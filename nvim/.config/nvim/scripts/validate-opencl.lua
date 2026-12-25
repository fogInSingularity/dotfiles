-- Run with the normal config and an installed clangd:
-- NVIM_OFFLINE=1 NVIM_BUNDLE_BUILD=1 nvim --headless -i NONE \
--   '+luafile .config/nvim/scripts/validate-opencl.lua'
local root = vim.fn.tempname()
local path = root .. "/opencl-sort/kernels/fill.cl"
local lines = {
	"// OpenCL must be detected without a leading block comment.",
	"__kernel void fill(__global float4 *out) {",
	"    size_t i = get_global_id(0);",
	"    out[i] = (float4)(1.0f);",
	"    barrier(CLK_GLOBAL_MEM_FENCE);",
	"}",
}
local published = {}
local handler = vim.lsp.handlers["textDocument/publishDiagnostics"]
vim.lsp.handlers["textDocument/publishDiagnostics"] = function(err, result, ctx, config)
	if result then
		published[result.uri] = result.diagnostics
	end
	return handler(err, result, ctx, config)
end

local ok, err = xpcall(function()
	for _, filename in ipairs({ "kernel.cl", "empty.cl", path }) do
		assert(vim.filetype.match({ filename = filename }) == "opencl", "wrong filetype: " .. filename)
	end
	assert(vim.filetype.match({ filename = "main.c" }) == "c")
	assert(vim.filetype.match({ filename = "main.cpp" }) == "cpp")
	assert(vim.filetype.match({ filename = "script.lisp" }) == "lisp")
	assert(vim.treesitter.language.get_lang("opencl") == "c")

	vim.fn.mkdir(root .. "/.git", "p")
	vim.fn.mkdir(vim.fs.dirname(path), "p")
	vim.fn.writefile(lines, path)
	vim.cmd.edit(vim.fn.fnameescape(path))
	local bufnr = vim.api.nvim_get_current_buf()
	local uri = vim.uri_from_bufnr(bufnr)
	assert(vim.bo.filetype == "opencl")
	assert(vim.bo.cindent, "C indentation is not enabled")
	assert(vim.bo.commentstring == "/* %s */", "missing OpenCL comment settings")
	for _, check in ipairs({
		{ 2, "__kernel", "openclStorageClass" },
		{ 2, "__global", "openclStorageClass" },
		{ 2, "float4", "openclType" },
		{ 3, "get_global_id", "openclFunction" },
		{ 5, "CLK_GLOBAL_MEM_FENCE", "openclConstant" },
	}) do
		local row, word, expected = unpack(check)
		local col = assert(lines[row]:find(word, 1, true))
		assert(vim.fn.synIDattr(vim.fn.synID(row, col, 1), "name") == expected, "missing syntax: " .. word)
	end
	print("PASS OpenCL detection, syntax, indentation and parser mapping")

	require("lazy").load({ plugins = { "conform.nvim" } })
	local conform = require("lazy.core.config").plugins["conform.nvim"]
	local opts = require("lazy.core.plugin").values(conform, "opts", false)
	assert(opts.format_on_save(bufnr) == nil, "OpenCL must not autoformat on save, like C/C++")

	local client
	assert(
		vim.wait(15000, function()
			client = vim.lsp.get_clients({ bufnr = bufnr, name = "clangd" })[1]
			return client and client.initialized and published[uri] ~= nil
		end, 50),
		"clangd did not attach and publish diagnostics"
	)
	for _, diagnostic in ipairs(published[uri]) do
		assert(diagnostic.severity ~= vim.diagnostic.severity.ERROR, diagnostic.message)
	end
	print("PASS clangd parses OpenCL qualifiers, vector types and built-ins without errors")

	local function request(method, params)
		local response, request_err = client:request_sync(method, params, 10000, bufnr)
		assert(response, request_err)
		assert(not response.err, vim.inspect(response.err))
		assert(response.result ~= nil and response.result ~= vim.NIL, "empty result: " .. method)
		return response.result
	end
	local character = assert(lines[3]:find("get_global_id", 1, true)) - 1 + #"get_global_"
	local params = { textDocument = { uri = uri }, position = { line = 2, character = character } }
	local hover = request("textDocument/hover", params)
	assert(vim.inspect(hover):find("get_global_id", 1, true), "missing built-in hover")
	-- Clang's lazily declared OpenCL built-ins are not all offered as completions;
	-- verify semantic completion using the kernel's output parameter instead.
	params.position = { line = 3, character = assert(lines[4]:find("out", 1, true)) }
	local completion = request("textDocument/completion", params)
	local found = false
	for _, item in ipairs(completion.items or completion) do
		if vim.trim(item.label) == "out" then
			found = true
			break
		end
	end
	assert(found, "missing kernel parameter completion: " .. vim.inspect(completion))
	local definitions = request("textDocument/definition", params)
	assert(definitions[1] and definitions[1].range.start.line == 1, "missing kernel parameter definition")
	request("textDocument/formatting", {
		textDocument = { uri = uri },
		options = { tabSize = 4, insertSpaces = true },
	})
	print("PASS OpenCL hover, completion, definition and manual LSP formatting")

	published[uri] = nil
	vim.api.nvim_buf_set_lines(bufnr, 3, 4, false, { "    out[i] = missing_opencl_symbol;" })
	assert(
		vim.wait(10000, function()
			for _, diagnostic in ipairs(published[uri] or {}) do
				if diagnostic.message:find("missing_opencl_symbol", 1, true) then
					return true
				end
			end
		end, 50),
		"clangd did not diagnose an invalid OpenCL symbol"
	)
	print("PASS OpenCL error diagnostics")
end, debug.traceback)

vim.lsp.handlers["textDocument/publishDiagnostics"] = handler
vim.fn.delete(root, "rf")
if not ok then
	io.stderr:write(err .. "\n")
	vim.cmd("cquit 1")
else
	vim.cmd("qa!")
end
