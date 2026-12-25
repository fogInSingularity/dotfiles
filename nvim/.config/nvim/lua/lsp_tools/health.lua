local M = {}

local language_servers = {
	{ name = "clangd", executable = "clangd", filetype = "C/C++/CUDA/OpenCL" },
	{ name = "autotools_ls", executable = "autotools-language-server", filetype = "make" },
	{ name = "neocmake", executable = "neocmakelsp", filetype = "CMake" },
	{ name = "pylsp", executable = "pylsp", filetype = "Python" },
	{ name = "bashls", executable = "bash-language-server", filetype = "Bash" },
	{ name = "jsonls", executable = "vscode-json-language-server", filetype = "JSON" },
	{ name = "tclsp", executable = "tclsp", filetype = "tcl/xdc" },
	{ name = "slang_server", executable = "slang-server", filetype = "verilog/systemverilog" },
}

function M.check()
	vim.health.start("configured language servers")

	for _, server in ipairs(language_servers) do
		if vim.lsp.config[server.name] then
			vim.health.ok(("Configured %s for %s"):format(server.name, server.filetype))
		else
			vim.health.error(("Missing LSP configuration: %s"):format(server.name))
		end

		if vim.fn.executable(server.executable) == 1 then
			vim.health.ok(("Found executable: %s"):format(server.executable))
		else
			vim.health.error(("Missing executable: %s (run :MasonToolsInstallSync)"):format(server.executable))
		end
	end

	local expected_filetypes = {
		["main.c"] = "c",
		["main.cpp"] = "cpp",
		["kernel.cl"] = "opencl",
		["Makefile"] = "make",
		["CMakeLists.txt"] = "cmake",
		["script.py"] = "python",
		["script.sh"] = "sh",
		["data.json"] = "json",
		["data.jsonc"] = "jsonc",
		["design.tcl"] = "tcl",
		["constraints.xdc"] = "xdc",
		["module.v"] = "verilog",
		["module.sv"] = "systemverilog",
	}

	for filename, expected in pairs(expected_filetypes) do
		local actual = vim.filetype.match({ filename = filename })
		if actual == expected then
			vim.health.ok(("%s is detected as %s"):format(filename, expected))
		else
			vim.health.error(("%s is detected as %s; expected %s"):format(filename, actual or "none", expected))
		end
	end

	vim.health.info(
		"Run nvim --headless '+luafile ~/.config/nvim/scripts/validate-lsps.lua' to verify that every server attaches."
	)
end

return M
