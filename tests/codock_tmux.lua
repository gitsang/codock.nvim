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

local function assert_eq(actual, expected, message)
	if actual ~= expected then
		fail(string.format("%s (expected %q, got %q)", message, tostring(expected), tostring(actual)))
	end
end

---Run a tmux command against the current test server.
---@param args string[]
---@return string|nil
local function tmux_out(args)
	local cmd = { "tmux" }
	vim.list_extend(cmd, args)
	local output = vim.fn.system(cmd)
	if vim.v.shell_error ~= 0 then
		return nil
	end
	return (output:gsub("[\r\n]+$", ""))
end

local function run_test()
	local tmux = require("codock.tmux")
	local utils = require("codock.utils")

	require("codock").setup({
		width = 40,
		codock_cmd = "cat",
		copy_to_clipboard = false,
		tmux = true,
	})

	assert_true(tmux.available(), "tmux mode should be active inside a tmux session")
	assert_true(tmux.enabled(), "tmux = true should enable tmux mode")

	local nvim_pane = vim.env.TMUX_PANE
	assert_true(nvim_pane ~= nil and nvim_pane ~= "", "Expected TMUX_PANE in the test session")

	local function pane_count()
		local output = tmux_out({ "list-panes", "-t", nvim_pane, "-F", "#{pane_id}" })
		if not output or output == "" then
			return 0
		end
		local count = 0
		for _ in output:gmatch("[^\n]+") do
			count = count + 1
		end
		return count
	end

	local function pane_width(pane)
		return tonumber(tmux_out({ "display-message", "-p", "-t", pane, "#{pane_width}" }) or "")
	end

	local function pane_exists(pane)
		return tmux_out({ "display-message", "-p", "-t", pane, "#{pane_id}" }) == pane
	end

	local function wait_for_capture(pane, needle)
		return vim.wait(2000, function()
			local output = tmux_out({ "capture-pane", "-p", "-t", pane }) or ""
			return output:find(needle, 1, true) ~= nil
		end, 50)
	end

	vim.cmd("enew")
	local nvim_window_count = #vim.api.nvim_list_wins()

	-- :Codock opens slot 1 as a tmux pane beside Neovim instead of a Neovim split.
	vim.cmd("Codock")
	assert_eq(
		#vim.api.nvim_list_wins(),
		nvim_window_count,
		"Codock must not split Neovim while tmux mode is active"
	)
	local pane1 = tmux.get_pane(1)
	assert_true(pane1 ~= nil, "Codock should create a tmux pane for slot 1")
	assert_eq(pane_count(), 2, "Expected the codock pane next to Neovim's tmux pane")
	assert_eq(pane_width(pane1), 40, "Slot 1 pane should use the configured width")

	-- Toggling hides the pane without killing its process.
	vim.cmd("Codock")
	assert_eq(tmux.get_pane(1), pane1, "Hiding should keep the same tmux pane")
	assert_eq(pane_count(), 1, "Hidden pane should leave Neovim's tmux window")
	assert_true(pane_exists(pane1), "Hidden pane process should stay alive")

	-- Toggling again joins the same pane back beside Neovim.
	vim.cmd("Codock")
	assert_eq(tmux.get_pane(1), pane1, "Showing should reuse the same tmux pane")
	assert_eq(pane_count(), 2, "Shown pane should be back beside Neovim")
	assert_eq(pane_width(pane1), 40, "Shown pane should keep the configured width")

	-- Slots work in tmux mode as well.
	vim.cmd("2Codock")
	local pane2 = tmux.get_pane(2)
	assert_true(pane2 ~= nil and pane2 ~= pane1, "Slot 2 should create a distinct pane")
	assert_eq(pane_count(), 3, "Expected both codock panes beside Neovim")

	-- Sending a file position reopens the hidden most recently used pane and
	-- types into it through tmux.
	vim.cmd("2Codock")
	assert_eq(pane_count(), 2, "Slot 2 should be hidden again")
	-- Return tmux focus to Neovim's pane, as it would be when a mapping runs.
	tmux_out({ "select-pane", "-t", nvim_pane })
	vim.cmd("edit tests/codock_tmux_target.lua")
	vim.api.nvim_buf_set_lines(0, 0, -1, false, { "alpha" })
	vim.cmd("1")
	vim.cmd("CodockFilePosPaste @")
	assert_true(
		wait_for_capture(pane2, "@tests/codock_tmux_target.lua:L1"),
		"Paste should send the file position to the most recently used tmux pane"
	)
	assert_eq(pane_count(), 3, "Paste should show the hidden pane again")

	-- CodockWidth resizes visible panes and remembers the width for hidden ones.
	vim.cmd("CodockWidth 30")
	assert_eq(pane_width(pane1), 30, "Slot 1 pane should be resized by CodockWidth")
	assert_eq(pane_width(pane2), 30, "Slot 2 pane should be resized by CodockWidth")
	vim.cmd("2Codock")
	vim.cmd("CodockWidth 35")
	assert_eq(pane_width(pane1), 35, "Visible slot 1 pane should be resized to 35")
	vim.cmd("2Codock")
	assert_eq(pane_width(pane2), 35, "Shown slot 2 pane should use the width set while hidden")

	-- Turning tmux mode off hides managed panes and falls back to Neovim splits.
	vim.cmd("CodockTmux off")
	assert_true(not tmux.enabled(), "CodockTmux off should disable tmux mode")
	assert_eq(pane_count(), 1, "Disabling tmux mode should hide managed panes")
	assert_true(pane_exists(pane1), "Pane processes should survive disabling tmux mode")

	nvim_window_count = #vim.api.nvim_list_wins()
	vim.cmd("Codock")
	assert_eq(
		#vim.api.nvim_list_wins(),
		nvim_window_count + 1,
		"With tmux mode off Codock should open a Neovim split"
	)
	local term_buf = vim.api.nvim_get_current_buf()
	vim.cmd("stopinsert")
	assert_true(utils.is_codock_terminal(term_buf), "Fallback should be a codock terminal buffer")

	-- Turning it back on reuses the hidden tmux pane.
	vim.cmd("CodockTmux on")
	assert_true(tmux.enabled(), "CodockTmux on should enable tmux mode")
	vim.cmd("Codock")
	assert_eq(pane_count(), 2, "Re-enabled tmux mode should show the hidden pane again")
	assert_eq(pane_width(pane1), 35, "Re-shown pane should keep the last CodockWidth")
	vim.cmd("CodockTmux status")
end

if vim.env.CODOCK_TMUX_TEST_CHILD == "1" then
	local status_path = vim.env.CODOCK_TMUX_TEST_STATUS
	local ok, err = xpcall(run_test, debug.traceback)
	if ok then
		vim.fn.writefile({ "PASS" }, status_path)
	else
		vim.fn.writefile({ tostring(err) }, status_path)
	end
	vim.cmd("qa!")
end

-- Run the real test inside an isolated tmux server so the user's tmux session
-- is never touched.
local pid = tostring(vim.fn.getpid())
local socket = "codock-tmux-test-" .. pid
local status_path = "/tmp/codock-tmux-test-" .. pid .. ".status"
local log_path = "/tmp/codock-tmux-test-" .. pid .. ".log"
local script = string.format(
	"CODOCK_TMUX_TEST_CHILD=1 CODOCK_TMUX_TEST_STATUS=%s nvim --headless -u NONE -l tests/codock_tmux.lua > %s 2>&1",
	status_path,
	log_path
)

vim.fn.system({
	"env",
	"-u",
	"TMUX",
	"-u",
	"TMUX_PANE",
	"tmux",
	"-L",
	socket,
	"new-session",
	"-d",
	"-s",
	"main",
	"-x",
	"200",
	"-y",
	"50",
	"-c",
	root,
	script,
})

local finished = vim.wait(20000, function()
	return vim.uv.fs_stat(status_path) ~= nil
end, 50)

local status = finished and table.concat(vim.fn.readfile(status_path), "\n") or nil
local log = vim.uv.fs_stat(log_path) and table.concat(vim.fn.readfile(log_path), "\n") or nil
vim.fn.system({ "tmux", "-L", socket, "kill-server" })
vim.fn.delete(status_path)
vim.fn.delete(log_path)

if status == "PASS" then
	print("codock tmux pane mode works")
	return
end

if status then
	fail(status)
end

fail(log ~= nil and log ~= "" and log or "codock tmux test timed out without output")
