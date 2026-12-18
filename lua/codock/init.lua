local M = {}
local utils = require("codock.utils")
local terminal = require("codock.terminal")
local tmux = require("codock.tmux")
local commands = require("codock.commands")

---@class CodockOptions
---@field width? integer
---@field codock_cmd? string
---@field copy_to_clipboard? boolean
---@field header? boolean
---@field open_path_on_click? boolean
---@field follow_output? boolean
---@field tmux? boolean
---@field root? "git"|"cwd"
---@field actions? CodockAction[]

---Setup function for codock.nvim
---@param opts? CodockOptions
function M.setup(opts)
	opts = opts or {}

	local state = {
		width = opts.width or 80,
		codock_cmd = opts.codock_cmd or "codock",
	}
	local copy_to_clipboard = opts.copy_to_clipboard ~= false -- default to true
	local augroup = vim.api.nvim_create_augroup("codock_nvim", { clear = true })

	-- Highlight group for the terminal slot header. `default = true` keeps
	-- any definition the user already made.
	vim.api.nvim_set_hl(0, "CodockHeader", { link = "StatusLine", default = true })
	terminal.enable_header(opts.header ~= false)
	terminal.enable_open_path_on_click(opts.open_path_on_click ~= false)

	-- Whether to open terminals as tmux panes when Neovim runs inside tmux.
	-- Runtime toggling is done with `:CodockTmux`.
	tmux.enable(opts.tmux == true)

	-- Where new terminals start: the git project root, or the current working
	-- directory. Runtime toggling is done with `:CodockRoot`.
	if not utils.set_root_mode(opts.root or "git") then
		vim.notify(
			string.format('Codock root expects "git" or "cwd", got %s', vim.inspect(opts.root)),
			vim.log.levels.ERROR
		)
	end

	-- Whether an unfocused terminal keeps following the latest output. Runtime
	-- toggling is done with `:CodockScroll`.
	terminal.set_augroup(augroup)
	terminal.enable_follow_output(opts.follow_output ~= false)

	-- Track the most recently focused codock terminal so commands such as
	-- CodockFilePosPaste and CodockActions send to the terminal the user
	-- last used instead of the first terminal buffer.
	vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter" }, {
		group = augroup,
		callback = function()
			utils.track_current_codock_terminal()
		end,
	})

	local function send(text)
		terminal.send_or_open(text, state.width, state.codock_cmd, augroup)
	end

	local default_actions = require("codock.actions.default").create({
		copy_to_clipboard = copy_to_clipboard,
		send = send,
	})

	-- Initialize actions array if not provided
	if not opts.actions then
		opts.actions = {}
	end

	-- Load default actions and insert them at the beginning
	for i = #default_actions.actions, 1, -1 do
		table.insert(opts.actions, 1, default_actions.actions[i])
	end

	commands.register({
		state = state,
		augroup = augroup,
		actions = opts.actions,
		send = send,
	})

	default_actions.register_commands()
end

return M
