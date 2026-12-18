local root = vim.fn.getcwd()
vim.opt.runtimepath:prepend(root)

local function fail(message)
	error(message, 0)
end

local function assert_true(condition, message)
	if not condition then
		fail(message)
	end
end

local function assert_eq(expected, actual, message)
	if expected ~= actual then
		fail(string.format("%s (expected %q, got %q)", message, tostring(expected), tostring(actual)))
	end
end

local utils = require("codock.utils")

require("codock").setup({
	width = 40,
	codock_cmd = "cat",
	copy_to_clipboard = false,
})

assert_eq("git", utils.root_mode(), "root should default to the git project root")

-- Run from a subdirectory of the git repo so the git root and the current
-- working directory differ.
local subdir = root .. "/.tmp_codock_root_test"
vim.fn.mkdir(subdir, "p")
vim.cmd("cd " .. vim.fn.fnameescape(subdir))

-- Default: slot 1 starts in the git project root.
vim.cmd("enew")
vim.cmd("Codock")
local term1_buf = vim.api.nvim_get_current_buf()
vim.cmd("stopinsert")
assert_true(vim.bo[term1_buf].buftype == "terminal", "Codock did not open a terminal buffer")
assert_eq(root, utils.get_terminal_cwd(), "slot 1 should start in the git project root")

-- Temporarily switch to the current path; the next slot starts there.
vim.cmd("CodockRoot cwd")
assert_eq("cwd", utils.root_mode(), "CodockRoot cwd should switch the mode")

vim.cmd("2Codock")
local term2_buf = vim.api.nvim_get_current_buf()
vim.cmd("stopinsert")
assert_true(vim.bo[term2_buf].buftype == "terminal", "2Codock did not open a terminal buffer")
assert_eq(subdir, utils.get_terminal_cwd(), "slot 2 should start in the current path")

-- Toggling switches back to the git project root.
vim.cmd("CodockRoot toggle")
assert_eq("git", utils.root_mode(), "CodockRoot toggle should switch back to the git root")

vim.cmd("3Codock")
local term3_buf = vim.api.nvim_get_current_buf()
vim.cmd("stopinsert")
assert_true(vim.bo[term3_buf].buftype == "terminal", "3Codock did not open a terminal buffer")
assert_eq(root, utils.get_terminal_cwd(), "slot 3 should start in the git project root again")

-- An unknown argument leaves the mode alone.
vim.cmd("CodockRoot cwd")
-- The error notification surfaces as an error inside `:CodockRoot`.
pcall(vim.cmd, "CodockRoot nonsense")
assert_eq("cwd", utils.root_mode(), "an invalid argument should not change the mode")
vim.cmd("CodockRoot git")

-- The setup option sets the initial value.
require("codock").setup({
	width = 40,
	codock_cmd = "cat",
	copy_to_clipboard = false,
	root = "cwd",
})
assert_eq("cwd", utils.root_mode(), "root = 'cwd' should switch the mode")

require("codock").setup({
	width = 40,
	codock_cmd = "cat",
	copy_to_clipboard = false,
})
assert_eq("git", utils.root_mode(), "root defaults to the git project root")

vim.cmd("cd " .. vim.fn.fnameescape(root))
vim.fn.delete(subdir, "rf")

print("codock root mode switches between the git project root and the current path")
vim.cmd("qa!")
