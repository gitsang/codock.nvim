# AGENTS.md

## Project Overview

This is a Neovim plugin written in Lua that opens a terminal with AI CLI tools (crush, opencode, claude, gemini-cli, etc.) in a vertical split.

## Commands

- No specific build commands identified
- No linting commands identified
- No testing framework identified

## Code Style Guidelines

- Language: Lua
- Follow general Lua best practices:
  - Use snake_case for variables and functions
  - Use PascalCase for classes/modules
  - Indent with 2 spaces
  - Limit lines to 100 characters
  - Use descriptive variable names
  - Comment public APIs

## Error Handling

- Use Lua's error() function for runtime errors
- Return nil, error_message for recoverable errors
- Use assert() for debugging/precondition checks

## Imports

- Use require() for module imports
- Group standard library imports separately from local imports

## Testing

- No established testing framework found
- When adding tests, consider using plenary.nvim test framework

## Plugin Structure

- `lua/codock/init.lua` - setup orchestration and default action wiring
- `lua/codock/terminal.lua` - terminal slot registry, window/buffer lifecycle,
  slot header (winbar), and the scroll-to-bottom-on-blur hook
  (`enable_follow_output`)
- `lua/codock/commands.lua` - user command registration (`Codock`, `CodockActions`, `CodockWidth`, `CodockScroll`, `CodockTmux`, `CodockRoot`)
- `lua/codock/tmux.lua` - optional tmux pane backend: creates/toggles panes by
  slot, hides them in a detached `codock-hidden` session, sends text with
  `send-keys`, and resizes panes for `CodockWidth`
- `lua/codock/actions/select.lua` - action popup selection and execution
- `lua/codock/actions/default.lua` - built-in action composition and command registration
- `lua/codock/actions/file_position.lua` - file position yank/paste actions
- `lua/codock/actions/analyze_and_fix_diagnostics.lua` - diagnostics action
- `lua/codock/utils.lua` - shared visual selection, terminal, path helpers
  (including parsing a clicked file path out of terminal output, resolving it
  against the terminal cwd, and opening it in an editor window as a listed
  buffer)
- `lua/codock/open_path.lua` - click-to-open handling for file paths in terminal
  output (replaces the editor window's buffer, keeps it listed for the buffer
  line)
- Creates Codock user commands (Codock, CodockFilePos, CodockActions, CodockWidth, CodockScroll, CodockTmux, CodockRoot)
- `:CodockRoot` switches where new terminals start (`git` = git project root,
  the default, or `cwd` = current working directory; also `toggle`/`status` or
  the `root` option). The mode lives in `lua/codock/utils.lua` and is read by
  `find_project_root()`, so it applies to new terminals only
- `:CodockScroll` toggles the scroll-to-bottom-on-blur behavior (`on`/`off`/`toggle`/
  `status`, or the `follow_output` option); it re-registers or removes the
  `WinLeave`/`TermLeave` autocmds for every existing codock terminal. Turning it
  off also stops the `WinEnter` hook from re-entering terminal mode, since that
  would snap the viewport back to the end of the output
- Supports multiple AI CLI tools via codock_cmd option