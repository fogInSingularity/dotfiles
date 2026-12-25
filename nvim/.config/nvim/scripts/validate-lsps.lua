local checks = {
	{
		server = "clangd",
		executable = "clangd",
		filename = "main.c",
		text = "int main(void) { return 0; }\n",
	},
	{
		server = "clangd",
		executable = "clangd",
		filename = "kernel.cl",
		text = "__kernel void fill(__global float *out) { out[get_global_id(0)] = 1.0f; }\n",
	},
	{
		server = "autotools_ls",
		executable = "autotools-language-server",
		filename = "Makefile",
		text = "all:\n\t@true\n",
	},
	{
		server = "neocmake",
		executable = "neocmakelsp",
		filename = "CMakeLists.txt",
		text = "cmake_minimum_required(VERSION 3.20)\nproject(healthcheck C)\n",
	},
	{ server = "pylsp", executable = "pylsp", filename = "script.py", text = "value = 1\n" },
	{ server = "bashls", executable = "bash-language-server", filename = "script.sh", text = "#!/bin/bash\ntrue\n" },
	{ server = "jsonls", executable = "vscode-json-language-server", filename = "data.json", text = "{}\n" },
	{ server = "tclsp", executable = "tclsp", filename = "constraints.xdc", text = "set period 10\n" },
	{
		server = "slang_server",
		executable = "slang-server",
		filename = "module.sv",
		text = "module top(input logic clk); endmodule\n",
	},
}

local root = vim.fn.tempname()
vim.fn.mkdir(root .. "/.slang", "p")
vim.fn.mkdir(root .. "/.git", "p")

local failures = {}
for _, check in ipairs(checks) do
	if vim.fn.executable(check.executable) ~= 1 then
		table.insert(failures, ("%s: executable %s is missing"):format(check.server, check.executable))
	else
		local path = root .. "/" .. check.filename
		vim.fn.writefile(vim.split(check.text, "\n", { plain = true, trimempty = true }), path)
		vim.cmd.edit(vim.fn.fnameescape(path))

		local attached = vim.wait(10000, function()
			return #vim.lsp.get_clients({ bufnr = 0, name = check.server }) > 0
		end, 100)

		if attached then
			vim.api.nvim_out_write(("ok: %s attached to %s\n"):format(check.server, check.filename))
		else
			table.insert(failures, ("%s: did not attach to %s within 10 seconds"):format(check.server, check.filename))
		end
	end
end

vim.fn.delete(root, "rf")

if #failures > 0 then
	for _, failure in ipairs(failures) do
		vim.api.nvim_err_writeln("FAIL: " .. failure)
	end
	vim.cmd("cquit 1")
end

vim.api.nvim_out_write("All configured language servers attached successfully.\n\n")
vim.cmd.quitall()
