# Neovim config

This [LazyVim](https://www.lazyvim.org/) configuration sends file references and selected text to OpenCode sessions shared by Desktop and the TUI.

## First run

Install Neovim 0.12 or newer and Git. With an empty Neovim config directory, run:

```sh
config="${XDG_CONFIG_HOME:-$HOME/.config}/nvim"
git clone https://github.com/goszczynskip/nvim-config.git "$config"
```

Run `nvim` from your project directory and let lazy.nvim finish installing plugins.

## Send context to OpenCode

With OpenCode V2 on your `PATH`, start `nvim` in any terminal. Press `<Space>of` to send the current file path or `<Space>ol` to send the current line or exact Visual selection, including unsaved edits. Choose a session on first use. Neovim remembers it across buffers until you quit. Use `<Space>os` or `:OpenCodeSession` to switch and `:OpenCodeStatus` to check the destination.

The plugin adds context to the session inbox without starting the agent. A running agent may receive it during its current turn. Otherwise it waits for your next prompt. There is no editable draft attachment. File references require the server to have access to the file. Set `OPENCODE_NVIM_SERVER` to a trusted server URL before starting Neovim to override the shared local service.

### OpenCode Desktop

When OpenCode Desktop starts Neovim via **+ → IDE**, it sets `g:opencode_endpoint` and `g:opencode_directory`. Lua starts a WebSocket server on `127.0.0.1`, writes its port and credentials to an owner-only file and removes it on normal exit. References travel over the socket. `<Space>ol` attaches the current line or Visual selection (characterwise, linewise or blockwise) as a line-range card linked to the file. `<Space>of` attaches the whole file. `:OpenCodeStatus` shows `desktop=connected` while Desktop is connected.

## Local settings

The projects picker scans `~/workspace` by default. To use other directories, create `projects.local.lua` in the Neovim config directory. Git ignores this file.

```lua
return { "~/code", "~/work" }
```

## License

Licensed under [GPL-3.0](LICENSE). Files that come from the [LazyVim starter](https://github.com/LazyVim/starter) remain available under its Apache-2.0 license.
