local M = {}
local terminal = require("codock.terminal")
local tmux = require("codock.tmux")
local utils = require("codock.utils")
local action_select = require("codock.actions.select")

---@class CodockCommandState
---@field width integer
---@field codock_cmd string

---@class CodockCommandOptions
---@field state CodockCommandState
---@field augroup integer
---@field actions CodockAction[]
---@field send fun(text: string)

---Register the Codock user commands.
---@param opts CodockCommandOptions
function M.register(opts)
	local state = opts.state
	local augroup = opts.augroup
	local actions = opts.actions
	local send = opts.send

	-- Create Codock command. It toggles the terminal slot given by the count:
	--   :Codock       toggle slot 1
	--   :2Codock      toggle slot 2
	--   :3Codock pi   toggle slot 3 (using "pi" when slot 3 is created)
	vim.api.nvim_create_user_command("Codock", function(cmd_opts)
		local cmd = cmd_opts.args
		if cmd == "" then
			cmd = state.codock_cmd
		end

		-- A count typed before a mapping (e.g. 2<leader>CCP) is exposed in
		-- vim.v.count, while :2Codock is exposed in cmd_opts.count.
		local count = vim.v.count > 0 and vim.v.count or cmd_opts.count
		terminal.toggle(count, state.width, cmd, augroup)
	end, { nargs = "?", count = 1 })

	vim.api.nvim_create_user_command("CodockActions", function()
		action_select.run(actions, send)
	end, { range = true })

	-- Create CodockWidth command to resize all codock terminal windows at once.
	-- The new width is also used for terminals opened afterwards.
	vim.api.nvim_create_user_command("CodockWidth", function(cmd_opts)
		local new_width = state.width
		if cmd_opts.args ~= "" then
			local parsed = tonumber(cmd_opts.args)
			if not parsed or parsed < 1 then
				vim.notify("CodockWidth requires a positive integer width", vim.log.levels.ERROR)
				return
			end
			new_width = math.floor(parsed)
		end

		state.width = new_width
		local resized_count = terminal.resize_all(state.width)
		if resized_count == 0 then
			vim.notify(
				string.format("No codock terminal windows found; new windows will use width %d", state.width),
				vim.log.levels.INFO
			)
		end
	end, { nargs = "?" })

	-- Create CodockTmux command to toggle tmux pane mode.
	--   :CodockTmux         toggle
	--   :CodockTmux on      use tmux panes when inside tmux
	--   :CodockTmux off     always use Neovim splits
	--   :CodockTmux status  show the current mode
	vim.api.nvim_create_user_command("CodockTmux", function(cmd_opts)
		local arg = cmd_opts.args

		if arg == "status" then
			vim.notify("Codock tmux mode is " .. tmux.status_text(), vim.log.levels.INFO)
			return
		end

		local enabled
		if arg == "" or arg == "toggle" then
			enabled = not tmux.enabled()
		elseif arg == "on" then
			enabled = true
		elseif arg == "off" then
			enabled = false
		else
			vim.notify("CodockTmux expects on, off, toggle or status", vim.log.levels.ERROR)
			return
		end

		tmux.enable(enabled)
		vim.notify("Codock tmux mode turned " .. tmux.status_text(), vim.log.levels.INFO)
	end, {
		nargs = "?",
		complete = function()
			return { "on", "off", "toggle", "status" }
		end,
	})

	-- Create CodockScroll command to toggle the scroll-to-bottom-on-blur hook.
	--   :CodockScroll        toggle
	--   :CodockScroll on     keep following the latest output when unfocused
	--   :CodockScroll off    leave the viewport where the user put it
	--   :CodockScroll status show the current mode
	vim.api.nvim_create_user_command("CodockScroll", function(cmd_opts)
		local arg = cmd_opts.args

		if arg == "status" then
			vim.notify(
				string.format("Codock auto scroll is %s", terminal.follow_output_enabled() and "on" or "off"),
				vim.log.levels.INFO
			)
			return
		end

		local enabled
		if arg == "" or arg == "toggle" then
			enabled = not terminal.follow_output_enabled()
		elseif arg == "on" then
			enabled = true
		elseif arg == "off" then
			enabled = false
		else
			vim.notify("CodockScroll expects on, off, toggle or status", vim.log.levels.ERROR)
			return
		end

		terminal.enable_follow_output(enabled)
		vim.notify(
			string.format("Codock auto scroll turned %s", enabled and "on" or "off"),
			vim.log.levels.INFO
		)
	end, {
		nargs = "?",
		complete = function()
			return { "on", "off", "toggle", "status" }
		end,
	})

	-- Create CodockRoot command to switch where new terminals are started.
	--   :CodockRoot         toggle between the git project root and the current path
	--   :CodockRoot git     start in the git project root
	--   :CodockRoot cwd     start in the current working directory
	--   :CodockRoot status  show the current mode
	vim.api.nvim_create_user_command("CodockRoot", function(cmd_opts)
		local arg = cmd_opts.args

		if arg == "status" then
			vim.notify("Codock root mode is " .. utils.root_mode(), vim.log.levels.INFO)
			return
		end

		local mode
		if arg == "" or arg == "toggle" then
			mode = utils.root_mode() == "git" and "cwd" or "git"
		elseif arg == "git" or arg == "cwd" then
			mode = arg
		else
			vim.notify("CodockRoot expects git, cwd, toggle or status", vim.log.levels.ERROR)
			return
		end

		utils.set_root_mode(mode)
		vim.notify("Codock root mode turned " .. mode, vim.log.levels.INFO)
	end, {
		nargs = "?",
		complete = function()
			return { "git", "cwd", "toggle", "status" }
		end,
	})
end

return M
