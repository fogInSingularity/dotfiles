-- Run with the normal config (installed parsers: c, cpp, lua, python, systemverilog, tcl):
-- NVIM_OFFLINE=1 NVIM_BUNDLE_BUILD=1 nvim --headless -i NONE \
--   '+luafile .config/nvim/scripts/validate-indent-scopes.lua'
local nested = [[result = outer(
    first,
    inner(
        a,
        b
    ),
    last
)]]
local hdl = [[module top;
    always_comb begin
        result = outer(
            first,
            inner(
                a,
                b
            ),
            last
        );
        packet = {
            a,
            {
                b,
                c
            }
        };
    end
    child #(
        .WIDTH(
            param_fun(
                8
            )
        )
    ) u_child (
        .input_data(
            outer(
                a
            )
        ),
        .clk(clk)
    );
endmodule]]

-- Check: cursor row, expected node type, first/last row, guide column (zero-based).
local fixtures = {
	{
		filetypes = { "c", "cpp" },
		text = "void work(void) {\n    " .. nested:gsub("\n", "\n    ") .. ";\n}",
		checks = {
			{ 5, "argument_list", 4, 7, 8 },
			{ 3, "argument_list", 2, 9, 4 },
			{ 8, "argument_list", 2, 9, 4 },
		},
	},
	{
		filetypes = { "python" },
		text = nested,
		checks = {
			{ 4, "argument_list", 3, 6, 4 },
			{ 2, "argument_list", 1, 8, 0 },
		},
	},
	{
		filetypes = { "lua" },
		text = "local " .. nested,
		checks = {
			{ 4, "arguments", 3, 6, 4 },
			{ 2, "arguments", 1, 8, 0 },
		},
	},
	{
		filetypes = { "verilog", "systemverilog" },
		text = hdl,
		checks = {
			{ 6, "subroutine_call", 5, 8, 12 },
			{ 4, "subroutine_call", 3, 10, 8 },
			{ 9, "subroutine_call", 3, 10, 8 },
			{ 14, "concatenation", 13, 16, 12 },
			{ 12, "concatenation", 11, 17, 8 },
			{ 22, "subroutine_call", 21, 23, 12 },
			{ 21, "named_parameter_assignment", 20, 24, 8 },
			{ 20, "parameter_value_assignment", 19, 25, 4 },
			{ 28, "subroutine_call", 27, 29, 12 },
			{ 27, "named_port_connection", 26, 30, 8 },
			{ 31, "hierarchical_instance", 25, 32, 4 },
		},
	},
	{
		filetypes = { "systemverilog" },
		text = [[module top;
    always_comb begin
        if (enabled) begin
            result = data;
        end
    end
endmodule]],
		checks = { { 4, "seq_block", 3, 5, 8 } },
	},
	{
		filetypes = { "tcl", "xdc" },
		text = [=[proc work {} {
    set result [outer \
        $first \
        [inner \
            $a \
            $b \
        ] \
        $last \
    ]
    set patterns {
        {
            a
            b
        }
        c
    }
    if {$enabled} {
        puts $result
    }
}
create_clock \
    -period 10 \
    [get_ports \
        clk \
    ]]=],
		checks = {
			{ 5, "command", 4, 6, 8 },
			{ 3, "command", 2, 8, 4 },
			{ 8, "command", 2, 8, 4 },
			{ 12, "braced_word_simple", 11, 14, 8 },
			{ 15, "braced_word_simple", 10, 16, 4 },
			{ 18, "braced_word", 17, 19, 4 },
			{ 24, "command", 23, 24, 4 },
			{ 22, "command", 21, 25, 0 },
		},
	},
}

local function check_guides(bufnr, row, column)
	local namespace = vim.api.nvim_get_namespaces().indent_blankline
	local marks = vim.api.nvim_buf_get_extmarks(bufnr, namespace, { row - 1, 0 }, { row - 1, -1 }, {
		details = true,
	})
	for _, mark in ipairs(marks) do
		local col = 0
		for _, chunk in ipairs(mark[4].virt_text or {}) do
			local groups = type(chunk[2]) == "table" and chunk[2] or { chunk[2] }
			for _, group in ipairs(groups) do
				if group:match("^@ibl%.scope%.char%.") and col == column then
					return
				end
			end
			col = col + vim.fn.strdisplaywidth(chunk[1])
		end
	end
	error(("no active guide at row %d, column %d"):format(row, column))
end

local ok, err = xpcall(function()
	require("lazy").load({ plugins = { "indent-blankline.nvim" } })
	local ibl = require("ibl")
	local checked = 0
	for _, fixture in ipairs(fixtures) do
		for _, filetype in ipairs(fixture.filetypes) do
			vim.cmd.enew({ bang = true })
			local bufnr = vim.api.nvim_get_current_buf()
			local lines = vim.split(fixture.text, "\n", { plain = true })
			vim.api.nvim_buf_set_lines(bufnr, 0, -1, false, lines)
			-- Avoid starting LSPs: this test only needs the parser and IBL.
			vim.cmd("noautocmd setfiletype " .. filetype)
			vim.bo.shiftwidth = 4
			vim.bo.tabstop = 4
			assert(vim.treesitter.get_parser(bufnr), "missing parser: " .. filetype)
			-- Do not parse here: IBL must work without a syntax highlighter running.
			local config = require("ibl.config").get_config(bufnr)
			assert(config.scope.enabled and not config.scope.show_start and not config.scope.show_end)
			for _, check in ipairs(fixture.checks) do
				local row, node_type, first, last, column = unpack(check)
				local cursor_col = #lines[row]:match("^%s*")
				vim.api.nvim_win_set_cursor(0, { row, cursor_col })
				vim.cmd("normal! zz")
				vim.cmd.redraw()
				ibl.refresh(bufnr)
				local node = require("ibl.scope").get(bufnr, config)
				assert(node, "no scope: " .. filetype)
				local sr, _, er = node:range()
				assert(
					node:type() == node_type and sr + 1 == first and er + 1 == last,
					("%s row %d: got %s [%d,%d], expected %s [%d,%d]"):format(
						filetype,
						row,
						node:type(),
						sr + 1,
						er + 1,
						node_type,
						first,
						last
					)
				)
				check_guides(bufnr, row, column)
				checked = checked + 1
			end
			assert(vim.deep_equal(lines, vim.api.nvim_buf_get_lines(bufnr, 0, -1, false)))
			print("PASS " .. filetype .. ": scopes and rendered guides")
		end
	end
	print(("All %d indent scope checks passed."):format(checked))
end, debug.traceback)
if not ok then
	io.stderr:write(err .. "\n")
	vim.cmd("cquit 1")
else
	vim.cmd("qa!")
end
