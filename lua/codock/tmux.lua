local M = {}

-- Whether tmux pane mode is enabled. It only takes effect while Neovim runs
-- inside a tmux session and the tmux executable is available.
local enabled = false

-- slot -> tmux pane id (for example "%3")
local panes = {}
-- slot -> last known sidebar width
local widths = {}
-- The slot most recently created, shown or sent to.
local last_slot = nil

-- Panes that are hidden are moved to a detached session so the tmux window
-- list is not cluttered while the CLI process keeps running. The session is
-- created on demand and disappears once its last pane is joined back.
local HIDDEN_SESSION = "codock-hidden"

---Run a tmux command and return its trimmed stdout on success.
---@param args string[]
---@return string|nil output nil when tmux failed
local function run(args)
	local cmd = { "tmux" }
	vim.list_extend(cmd, args)
	local ok, output = pcall(vim.fn.system, cmd)
	if not ok or vim.v.shell_error ~= 0 then
		return nil
	end
	return (output:gsub("[\r\n]+$", ""))
end

---Whether Neovim was started inside a tmux session.
---@return boolean
local function in_tmux()
	return vim.env.TMUX ~= nil and vim.env.TMUX ~= ""
end

---Whether the tmux pane backend should be used right now.
---@return boolean
function M.available()
	return enabled and in_tmux() and vim.fn.executable("tmux") == 1
end

---Whether tmux pane mode is switched on.
---@return boolean
function M.enabled()
	return enabled
end

---Whether Neovim runs inside a tmux session.
---@return boolean
function M.in_tmux()
	return in_tmux()
end

---Get the tmux pane Neovim itself is running in.
---@return string|nil pane_id
local function nvim_pane()
	local pane = vim.env.TMUX_PANE
	if pane and pane ~= "" then
		return pane
	end
	return run({ "display-message", "-p", "#{pane_id}" })
end

---Get the tmux pane currently focused by the active client.
---@return string|nil pane_id
local function focused_pane()
	local pane = run({ "display-message", "-p", "#{pane_id}" })
	if not pane or pane == "" then
		return nil
	end
	return pane
end

---Check whether a pane still exists and return its id.
---@param pane string|nil
---@return boolean
local function pane_alive(pane)
	if type(pane) ~= "string" or pane == "" then
		return false
	end
	return run({ "display-message", "-p", "-t", pane, "#{pane_id}" }) == pane
end

---Get a tmux format field for a pane.
---@param pane string
---@param format string
---@return string|nil
local function pane_field(pane, format)
	local output = run({ "display-message", "-p", "-t", pane, format })
	if not output or output == "" then
		return nil
	end
	return output
end

---Whether a pane lives in the same tmux window as Neovim.
---@param pane string
---@return boolean
local function is_visible(pane)
	local target = nvim_pane()
	if not target then
		return false
	end
	local pane_win = pane_field(pane, "#{window_id}")
	local target_win = pane_field(target, "#{window_id}")
	return pane_win ~= nil and pane_win == target_win
end

---Return a live pane for a slot, forgetting panes whose process exited.
---@param slot integer
---@return string|nil pane
local function get_live_pane(slot)
	local pane = panes[slot]
	if not pane then
		return nil
	end
	if not pane_alive(pane) then
		panes[slot] = nil
		if last_slot == slot then
			last_slot = nil
		end
		return nil
	end
	return pane
end

---Move a pane to the detached hidden session, keeping its process alive.
---@param slot integer
---@param pane string
---@return boolean hidden
local function hide_pane(slot, pane)
	if not pane_alive(pane) then
		return false
	end

	local scratch_window = nil
	if not run({ "has-session", "-t", "=" .. HIDDEN_SESSION }) then
		scratch_window = run({
			"new-session",
			"-d",
			"-s",
			HIDDEN_SESSION,
			"-n",
			"scratch",
			"-P",
			"-F",
			"#{window_id}",
			"sleep 86400",
		})
		if not scratch_window or scratch_window == "" then
			scratch_window = nil
		else
			-- `destroy-unattached on` would kill the detached session and the
			-- CLI process with it, so opt this one session out.
			run({ "set-option", "-t", "=" .. HIDDEN_SESSION, "destroy-unattached", "off" })
		end
	end

	local ok = run({
		"break-pane",
		"-d",
		"-s",
		pane,
		"-n",
		"codock-" .. tostring(slot),
		"-t",
		HIDDEN_SESSION .. ":",
	}) ~= nil

	if scratch_window then
		run({ "kill-window", "-t", scratch_window })
	end

	return ok
end

---Join a hidden pane back into Neovim's tmux window and focus it.
---@param pane string
---@param width integer
---@return boolean shown
local function show_pane(pane, width)
	local target = nvim_pane()
	if not target or not pane_alive(pane) then
		return false
	end

	local width_text = tostring(width)
	if not is_visible(pane) then
		local joined = run({
			"join-pane",
			"-h",
			"-l",
			width_text,
			"-s",
			pane,
			"-t",
			target,
		})
		if not joined then
			return false
		end
	end

	run({ "resize-pane", "-t", pane, "-x", width_text })
	run({ "select-pane", "-t", pane })
	return pane_alive(pane)
end

---Split Neovim's tmux window and run the CLI command in the new pane.
---@param width integer
---@param codock_cmd string
---@param root string
---@return string|nil pane
local function create_pane(width, codock_cmd, root)
	local target = nvim_pane()
	if not target then
		return nil
	end

	-- Leave at least one column for the Neovim pane, like vsplit does.
	local window_width = tonumber(pane_field(target, "#{window_width}") or "")
	if window_width and window_width > 1 then
		width = math.min(width, window_width - 1)
	end
	width = math.max(1, math.floor(width))

	local pane = run({
		"split-window",
		"-h",
		"-l",
		tostring(width),
		"-c",
		root,
		"-t",
		target,
		"-P",
		"-F",
		"#{pane_id}",
		codock_cmd,
	})
	if not pane or pane == "" then
		return nil
	end

	run({ "select-pane", "-t", pane })
	return pane
end

---Resolve the pane text should go to.
---
---The focused pane wins when it is a codock pane, so clicking a sidebar pane
---with the mouse makes it the target. Otherwise the most recently used slot
---is used, falling back to the first live slot.
---@return integer|nil slot
---@return string|nil pane
function M.resolve_target()
	local focused = focused_pane()
	if focused then
		for slot, pane in pairs(panes) do
			if pane == focused and pane_alive(pane) then
				return slot, pane
			end
		end
	end

	if last_slot then
		local pane = get_live_pane(last_slot)
		if pane then
			return last_slot, pane
		end
	end

	local slot_list = {}
	for slot in pairs(panes) do
		table.insert(slot_list, slot)
	end
	table.sort(slot_list)
	for _, slot in ipairs(slot_list) do
		local pane = get_live_pane(slot)
		if pane then
			return slot, pane
		end
	end

	return nil, nil
end

---Toggle a codock tmux pane slot.
---
---A visible pane is moved to the hidden session (its process keeps running), a
---hidden pane is joined back into Neovim's tmux window, and a slot without a
---pane starts a new one.
---@param slot integer terminal slot (1-based)
---@param width integer sidebar width in columns
---@param codock_cmd string command to run
---@param root string working directory for the pane
---@return boolean ok
function M.toggle(slot, width, codock_cmd, root)
	widths[slot] = width

	local pane = get_live_pane(slot)
	if pane then
		if is_visible(pane) then
			hide_pane(slot, pane)
		else
			show_pane(pane, width)
		end
		last_slot = slot
		return true
	end

	local created = create_pane(width, codock_cmd, root)
	if not created then
		return false
	end
	panes[slot] = created
	last_slot = slot
	return true
end

---Show a tracked pane if it is hidden and focus it.
---@param slot integer
---@param pane string
---@param width integer
---@return boolean shown
function M.show(slot, pane, width)
	widths[slot] = width
	local shown = show_pane(pane, width)
	if shown then
		last_slot = slot
	end
	return shown
end

---Send text to the most recently used codock pane.
---@param text string text to send
---@return boolean sent
function M.send(text)
	local slot, pane = M.resolve_target()
	if not pane then
		return false
	end

	if not is_visible(pane) then
		if not show_pane(pane, widths[slot] or 80) then
			return false
		end
	else
		run({ "select-pane", "-t", pane })
	end

	local sent = run({ "send-keys", "-t", pane, "-l", "--", text })
	if not sent then
		return false
	end

	last_slot = slot
	return true
end

---Resize the codock panes in Neovim's tmux window to a new width.
---
---In a single-row tmux layout resizing one pane transfers the difference to
---the pane on its right, so a naive per-pane resize makes adjacent codock
---panes fight each other. Instead the desired width of every pane is computed
---first (with a non-codock pane absorbing the change) and then applied from
---left to right, leaving the last pane to fall into place.
---@param width integer
---@param codock_panes table<string, boolean>
---@return integer resized
local function resize_visible_panes(width, codock_panes)
	local codock_count = 0
	for _ in pairs(codock_panes) do
		codock_count = codock_count + 1
	end
	if codock_count == 0 then
		return 0
	end

	local target = nvim_pane()
	if not target then
		return 0
	end

	local output = run({
		"list-panes",
		"-t",
		target,
		"-F",
		"#{pane_id}\t#{pane_left}\t#{pane_top}\t#{pane_width}\t#{pane_height}",
	})
	if not output or output == "" then
		return 0
	end

	local infos = {}
	local same_row = true
	local row_top, row_height
	for line in output:gmatch("[^\n]+") do
		local id, left, top, pane_width, pane_height =
			line:match("^([^\t]+)\t(%d+)\t(%d+)\t(%d+)\t(%d+)$")
		if not id then
			same_row = false
			break
		end
		left, top = tonumber(left), tonumber(top)
		pane_width, pane_height = tonumber(pane_width), tonumber(pane_height)
		if row_top == nil then
			row_top, row_height = top, pane_height
		elseif top ~= row_top or pane_height ~= row_height then
			same_row = false
		end
		table.insert(infos, { id = id, left = left, width = pane_width })
	end

	if not same_row or #infos < 2 then
		for pane in pairs(codock_panes) do
			run({ "resize-pane", "-t", pane, "-x", tostring(width) })
		end
		return codock_count
	end

	table.sort(infos, function(a, b)
		return a.left < b.left
	end)

	-- Pick a non-codock pane (Neovim's pane when possible) to absorb the size
	-- change and clamp the width so it keeps at least one column.
	local anchor = nil
	local codock_width = 0
	for _, info in ipairs(infos) do
		if codock_panes[info.id] then
			codock_width = codock_width + info.width
		elseif info.id == target then
			anchor = info
		elseif not anchor then
			anchor = info
		end
	end
	if not anchor then
		return codock_count
	end

	local max_codock_width = math.floor((codock_width + anchor.width - 1) / codock_count)
	local target_width = math.max(1, math.min(width, max_codock_width))
	local anchor_delta = codock_width - codock_count * target_width

	for _, info in ipairs(infos) do
		if codock_panes[info.id] then
			info.desired = target_width
		else
			info.desired = info.width
		end
	end
	anchor.desired = anchor.desired + anchor_delta

	for index = 1, #infos - 1 do
		local info = infos[index]
		if info.desired ~= info.width then
			run({ "resize-pane", "-t", info.id, "-x", tostring(info.desired) })
		end
	end

	return codock_count
end

---Resize all visible codock panes to a new width.
---
---Hidden panes remember the width and are resized when they are shown again.
---@param width integer
---@return integer pane_count number of live codock panes
function M.resize_all(width)
	local pane_count = 0
	local visible = {}

	for slot, pane in pairs(panes) do
		if pane_alive(pane) then
			pane_count = pane_count + 1
			widths[slot] = width
			if is_visible(pane) then
				visible[pane] = true
			end
		else
			panes[slot] = nil
		end
	end

	resize_visible_panes(width, visible)

	return pane_count
end

---Get the working directory of the most recently used codock pane.
---@return string|nil cwd
function M.target_cwd()
	local _, pane = M.resolve_target()
	if not pane then
		return nil
	end
	return pane_field(pane, "#{pane_current_path}")
end

---Get the pane registered for a slot if it is still alive.
---@param slot integer
---@return string|nil pane
function M.get_pane(slot)
	return get_live_pane(slot)
end

---Hide all visible codock panes without stopping their processes.
function M.hide_all()
	for slot, pane in pairs(panes) do
		if pane_alive(pane) and is_visible(pane) then
			hide_pane(slot, pane)
		end
	end
end

---Enable or disable tmux pane mode.
---
---Turning it off hides the panes it manages so they do not linger next to
---Neovim splits; the processes keep running and come back when tmux mode is
---turned on again and the slot is toggled.
---@param value boolean
function M.enable(value)
	if not value and enabled then
		M.hide_all()
	end
	enabled = value
end

---Human-readable tmux mode status.
---@return string
function M.status_text()
	if not enabled then
		return "off"
	end
	if not in_tmux() then
		return "on (not inside tmux; using Neovim splits)"
	end
	if vim.fn.executable("tmux") ~= 1 then
		return "on (tmux executable not found; using Neovim splits)"
	end
	return "on (using tmux panes)"
end

return M
