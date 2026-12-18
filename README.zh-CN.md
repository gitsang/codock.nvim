# codock.nvim

[English](./README.md) | 中文

一个 Neovim 插件，在垂直分割窗口中打开运行 Coding Agent CLI 工具（crush、opencode、claude、gemini-cli 等）的终端。

![Preview](./resources/Preview.gif)

## 1. 安装

使用 [lazy.nvim](https://github.com/folke/lazy.nvim):

```lua
{
  'gitsang/codock.nvim',
  opts = {
    width = 80, -- 垂直分割窗口的宽度
    codock_cmd = "pi", -- 终端中运行的命令（pi、opencode、claude、codex 等）
    copy_to_clipboard = false, -- 复制到系统剪贴板
    header = true, -- 在每个终端窗口上方显示一行带槽位号的头部
    open_path_on_click = true, -- 点击终端中的文件路径时打开文件
    follow_output = true, -- 终端持续跟随最新输出（失焦与重新聚焦时均生效）
    tmux = false, -- 在 tmux 中运行时，将侧边栏作为 tmux pane 打开
    root = "git", -- 新终端的启动目录：git 项目根目录或当前路径（"git" 或 "cwd"）
    actions = {},
  },
  cmd = { "Codock", "CodockFilePosPaste", "CodockFilePosYank", "CodockActions", "CodockWidth", "CodockScroll", "CodockTmux", "CodockRoot" },
  keys = {
      { "<leader>CCO", "<cmd>Codock opencode<cr>", desc = "Toggle Opencode", mode = { "n", "v" } },
      { "<leader>CCC", "<cmd>Codock claude<cr>", desc = "Toggle Claude", mode = { "n", "v" } },
      { "<leader>CCX", "<cmd>Codock codex<cr>", desc = "Toggle Codex", mode = { "n", "v" } },
      { "<leader>CCP", "<cmd>Codock pi<cr>", desc = "Toggle Pi Agent", mode = { "n", "v" } },
      { "<leader>CCD", "<cmd>Codock dsh --profile tui<cr>", desc = "Toggle Deepseek Harness TUI", mode = { "n", "v" } },
      { "<leader>CY", ":'<,'>CodockFilePosYank<cr>", desc = "Copy file position", mode = { "n", "v" } },
      { "<leader>CP", ":'<,'>CodockFilePosPaste<cr>", desc = "Copy and paste file position", mode = { "n", "v" } },
      { "<leader>CA", ":'<,'>CodockActions<cr>", desc = "Run Codock actions", mode = { "n", "v" } },
  },
}
```

## 2. 使用方法

安装完成后，你可以运行以下命令：

### 2.1 Codock 命令

`:Codock` 命令会在垂直分割窗口中开启或隐藏 codock 终端。每个终端绑定一个数字槽位：

- `:Codock` - Toggle 槽位 1
- `:2:Codock` 或 `:2Codock` - Toggle 槽位 2
- `:3:Codock claude` - Toggle 槽位 3（槽位 3 不存在时使用 `claude` 创建）

如果槽位还没有终端，`:Codock` 会创建运行配置的 AI CLI 命令的终端。终端会在 git 项目根目录中启动；如果没有 git 仓库，则在当前工作目录中启动。设置 `root = "cwd"` 或执行 `:CodockRoot cwd` 可以改为在当前路径启动（见 [2.8 CodockRoot 命令](#28-codockroot-命令)）。如果槽位已有可见终端，`:Codock` 会隐藏它的窗口。如果槽位已有隐藏终端，`:Codock` 会在新分割窗口中重新显示它，并复用同一个 buffer 和进程。

count 在 mapping 前同样生效，因此 `2<leader>CCP` 会 toggle 上面配置中 `<leader>CCP` 对应的槽位 2。

你也可以在创建槽位时指定不同的 CLI 工具作为参数：

- `:Codock` - Toggle 槽位 1，使用 `codock_cmd` 配置的默认 CLI 工具
- `:Codock claude` - Toggle 槽位 1（槽位 1 不存在时使用 claude 创建）
- `:2Codock opencode` - Toggle 槽位 2（槽位 2 不存在时使用 opencode 创建）
- `:2Codock gemini-cli` - Toggle 槽位 2（槽位 2 不存在时使用 gemini-cli 创建）

> 如果需要在已有终端旁边运行另一个 CLI 工具，请使用其他槽位，例如 `:2Codock claude`。

每个可见终端会显示一行带有槽位号的头部，基于 `winbar` 选项绘制（需要 Neovim 0.11+；旧版本不显示头部）。头部使用 `CodockHeader` 高亮组（默认链接到 `StatusLine`），可通过 `header = false` 关闭。

### 2.2 CodockFilePosPaste 和 CodockFilePosYank 命令

- `:CodockFilePosPaste [prefix]` 命令复制相对文件路径和行/列信息，然后发送给 AI CLI 工具。例如，`:CodockFilePosPaste @` 会复制并发送 `@path/to/file.lua:L1`。
- `:CodockFilePosYank [prefix]` 命令仅复制相对文件路径和行/列信息。例如，`:CodockFilePosYank @` 会复制 `@path/to/file.lua:L1`。
- 可选前缀默认为空字符串。
- `:CodockFilePos [prefix]` 保留为 `:CodockFilePosPaste [prefix]` 的向后兼容别名。

### 2.3 CodockActions 命令

`:CodockActions` 命令会打开包含默认及自定义 Actions 的弹出选择器。默认 Actions 包括复制和发送文件位置，选择后会通过 `vim.ui.input()` 请求可选前缀。

需要向终端发送文本时（例如 `CodockFilePosPaste` 和 Actions），会优先发送到最近聚焦的 codock 终端；如果该终端窗口已隐藏，会先重新显示它。如果不存在 codock 终端，则自动打开一个。

你可以在 [自定义 Actions 教程](docs/actions.zh-CN.md) 中了解如何定义 prompt 及 execute Action。

### 2.4 CodockWidth 命令

`:CodockWidth [width]` 将所有已打开的 codock 终端窗口宽度统一调整为 `width`，之后新打开的终端也会使用该宽度。

- `:CodockWidth 30` - 将所有 codock 终端窗口宽度调整为 30 列
- `:CodockWidth` - 将所有 codock 终端窗口重置为当前使用的宽度

### 2.5 CodockScroll 命令

`:CodockScroll` 用于切换「自动滚动到底部」行为。默认情况下，codock 终端会持续跟随最新输出：失去焦点时自动滚动回底部（Neovim 仅在终端光标位于最后一行时才会跟随输出），重新聚焦窗口时自动进入终端模式。因此即使你在别处编辑，运行中的 CLI 会话也会持续跟随。

- `:CodockScroll` - 切换该行为
- `:CodockScroll off` - 保持你当前的滚动位置（CLI 继续输出时也能浏览历史）
- `:CodockScroll on` - 重新开启
- `:CodockScroll status` - 查看当前状态

关闭后两个环节都会停用：

- 失去焦点时不再滚动到底部。
- 重新聚焦窗口时不再自动进入终端模式，因此视口保持在你浏览的位置，而不会被终端光标（位于输出末尾）拉到底部。需要输入时自己按 `i` 或 `a` 进入终端模式。

修改会立即作用于所有已存在的 codock 终端，包括在关闭状态下创建的终端。

> 关闭该行为后，终端失焦期间产生的新输出仍会写入 buffer，CLI 不会停止；只是视口不再跟随。想看最新内容请自己向下滚或按 `G`。

可通过 `follow_output` 选项设置初始值，或用 `:CodockScroll off` 只在当前会话中关闭。

### 2.6 点击打开文件路径

在 codock 终端中点击文件路径，会在终端旁边的编辑器窗口中打开该文件，且不会离开终端模式，因此 CLI 会话可以继续运行。文件会像普通的 `:edit` 一样被打开：它成为一个已列出的 buffer（listed buffer），因此会出现在顶部的 buffer 栏（以及 `:ls`）中，原来显示的文件只需一次切换就能回来。

支持的格式：

- `src/main.lua` - 打开该文件
- `src/main.lua:42` - 打开该文件并跳转到第 42 行
- `src/main.lua:42:7` - 打开该文件并跳转到第 42 行第 7 列
- `src/main.lua:42-50` - 行范围，跳转到第 42 行
- `src/main.lua#L42` - GitHub 风格的行号链接
- `src/main.lua:42:7:some text` - `grep`/ripgrep 的匹配输出，后面的文本会被忽略
- `b/src/main.lua` - git diff 的路径，`a/` 和 `b/` 前缀会被自动去掉

路径可以被引号、反引号、圆括号、方括号或尖括号包裹；路径后面的标点（如 `see src/main.lua.`）不会被视为文件名的一部分。绝对路径和 `~/` 路径同样可用，`@` 前缀（`:CodockFilePosYank` 会生成）会被忽略。

相对路径会优先相对于终端工作目录解析，其次相对于 Neovim 的工作目录解析，因此即使 CLI 切换过目录，它输出的路径也能正确解析。

> 点击的文本必须对应一个**真实存在**的文件。CLI 只输出裸文件名（例如真实位置是 `lua/codock/utils.lua` 但只打印了 `utils.lua`）、相对于 CLI 知道而 Neovim 不知道的目录的路径、或指向目录的路径，都不会被打开。文件名中含有与正文常用符号相同字符（空格、括号、逗号、`#` 等）的情况也能识别：只有当更宽的候选字符串确实对应存在于磁盘上的文件时才会被采纳。

只有当光标下的文本能解析为已存在的文件时才会处理点击；其他点击保持原有行为，包括文本选择和把点击事件透传给 CLI。

关闭该功能：

```lua
opts = {
  open_path_on_click = false,
}
```

### 2.7 CodockTmux 命令

设置 `tmux = true`（或执行 `:CodockTmux on`）后，当 Neovim 运行在 tmux 中时，codock 会把侧边栏作为 tmux pane 打开；不在 tmux 中时仍使用 Neovim 分割窗口。运行时可随时切换：

- `:CodockTmux` - 切换 tmux pane 模式
- `:CodockTmux on` - 在 tmux 中使用 tmux pane
- `:CodockTmux off` - 始终使用 Neovim 分割窗口
- `:CodockTmux status` - 查看当前模式

在 tmux pane 模式下：

- `:Codock`、数字槽位（`:2Codock`）和命令参数（`:3Codock claude`）都会打开/切换 tmux pane：在 Neovim 所在 pane 右侧按配置的宽度分割，并工作于项目根目录。
- 切换可见 pane 时，会将其移动到独立的 `codock-hidden` tmux 会话中以隐藏，CLI 进程继续运行；再次切换会把同一个 pane 接回 Neovim 旁边。
- `:CodockFilePosPaste`、`:CodockFilePos` 和 `:CodockActions` 会把文本发送到当前聚焦的 codock pane（否则发送到最近使用的 pane）；若目标 pane 已隐藏，会先重新显示。新建 pane 时与 Neovim 终端一样会等待启动。
- 文件位置中的相对路径基于 tmux pane 的当前工作目录计算。
- `:CodockWidth` 会调整所有可见 codock pane 的宽度；隐藏的 pane 会记住新宽度，在重新显示时生效。

依赖 Neovim 终端 buffer 的功能不适用于 tmux pane：`:CodockScroll`、槽位头部（`header`）以及点击打开文件（`open_path_on_click`），这些在 tmux pane 中由 tmux 负责。

关闭 tmux 模式时会隐藏它管理的 pane；相关进程仍然存活，重新开启 tmux 模式并切换对应槽位即可恢复。

### 2.8 CodockRoot 命令

新终端默认在 git 项目根目录启动；没有 git 仓库时在当前工作目录启动。`:CodockRoot` 可在运行时在这两个位置之间切换：

- `:CodockRoot` - 在 git 项目根目录与当前路径之间切换
- `:CodockRoot git` - 在 git 项目根目录启动
- `:CodockRoot cwd` - 在当前工作目录启动（遵循 `:cd`/`:lcd`/`:tcd`）
- `:CodockRoot status` - 查看当前模式

可通过 `root` 选项（`"git"`，默认值，或 `"cwd"`）设置初始值，或用 `:CodockRoot cwd` 只在当前会话中修改。该模式只影响之后新建的终端：已有终端的槽位会保持其进程启动时的目录，因此需要用其他槽位（例如 `:2Codock`）在新目录中打开终端。

```lua
opts = {
  root = "cwd",
}
```

## 3. 支持的 AI CLI 工具

本插件支持多种 AI CLI 工具：

- `crush` - [Crush CLI](https://github.com/charmbracelet/crush)
- `opencode` - OpenCode
- `claude` - Claude Code
- `gemini-cli` - Gemini CLI

只需将 `codock_cmd` 选项设置为你首选的 AI CLI 工具即可。

## 4. 常见问题

### 4.1 自动滚动到底部

当 codock 终端窗口失去焦点时，插件会自动将其滚动到底部，以便持续跟随最新输出（Neovim 仅在终端光标位于最后一行时才会跟随输出）；重新聚焦窗口时会自动进入终端模式。可用 `:CodockScroll` 在运行时切换：

```vim
:CodockScroll off
:CodockScroll on
:CodockScroll status
```

若想一开始就禁用，请设置选项：

```lua
opts = {
  follow_output = false,
}
```

关闭该行为后，聚焦 codock 终端会停在普通模式并保持你正在浏览的位置，而不会跳到输出末尾。这是有意为之：进入终端模式会把光标移到终端自身的光标（位于最后一行），Neovim 必须滚动视口才能让它可见。需要输入时按 `i` 或 `a` 即可。

该行为由 `codock_nvim` augroup 中的 autocmd 实现，同时注册在 `WinLeave` 和 `TermLeave` 两个事件上。`:CodockScroll off` 会彻底移除它们（之后新开的终端也不会注册），`:CodockScroll on` 则会为所有已存在的 codock 终端重新注册。`WinEnter` 上的 autocmd 无论开关都保留（它同时负责刷新槽位头部），但只在开启状态下才进入终端模式。

> 旧文档建议手动清除这些 autocmd（`:autocmd! codock_nvim WinLeave`）。现在请使用 `:CodockScroll off`，它同时覆盖之后新建的终端。

### 4.2 临时关闭点击路径打开文件

用于打开文件路径的 `<LeftMouse>` 映射设置在每一个 codock 终端 buffer 上。如果只想临时移除当前终端的映射：

```vim
:silent! tunmap <buffer> <LeftMouse>
:silent! nunmap <buffer> <LeftMouse>
```

或使用 Lua：

```lua
pcall(vim.keymap.del, { "n", "t" }, "<LeftMouse>", { buffer = 0 })
```

重启 Neovim 或新开一个 codock 终端即可恢复该映射；若要永久关闭，请设置 `open_path_on_click = false`。
