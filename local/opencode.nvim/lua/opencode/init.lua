local M = {}

local function send(first, last, lines)
  local file = vim.api.nvim_buf_get_name(0)
  if file == "" or vim.bo.buftype ~= "" then
    return vim.notify("OpenCode: open a file first", vim.log.levels.WARN)
  end
  if not vim.g.opencode_endpoint then
    return require("opencode.session").send(file, first, last, lines)
  end

  local root = vim.g.opencode_directory
  local path = vim.fs.relpath(vim.uv.fs_realpath(root) or root, vim.uv.fs_realpath(file) or file)
  if not path then
    return vim.notify("OpenCode: file outside the session folder", vim.log.levels.WARN)
  end
  require("opencode.desktop").send(lines and {
    file = path,
    startLine = first,
    endLine = last,
    text = table.concat(lines, "\n"),
  } or { path = path })
end

function M.file()
  send()
end

function M.line()
  local line = vim.fn.line(".")
  send(line, line, { vim.api.nvim_get_current_line() })
end

function M.selection()
  local a, b = vim.fn.getpos("v"), vim.fn.getpos(".")
  local lines = vim.fn.getregion(a, b, { type = vim.fn.mode() })
  vim.api.nvim_feedkeys(vim.keycode("<Esc>"), "nx", false)
  send(math.min(a[2], b[2]), math.max(a[2], b[2]), lines)
end

function M.setup()
  local command = vim.api.nvim_create_user_command
  command("OpenCodeAddFile", M.file, {})
  command("OpenCodeAddLine", M.line, {})
  vim.keymap.set("n", "<leader>of", M.file, { desc = "OpenCode: add file" })
  vim.keymap.set("n", "<leader>ol", M.line, { desc = "OpenCode: add line" })
  vim.keymap.set("x", "<leader>ol", M.selection, { desc = "OpenCode: add selection" })

  if vim.g.opencode_endpoint then
    local desktop = require("opencode.desktop")
    desktop.start(vim.g.opencode_endpoint)
    command("OpenCodeStatus", function()
      local status = desktop.connected() and "connected" or "disconnected"
      vim.notify("desktop=" .. status .. ", target=" .. vim.g.opencode_directory)
    end, {})
  else
    local session = require("opencode.session")
    local function pick()
      session.pick()
    end
    command("OpenCodeSession", pick, {})
    command("OpenCodeStatus", session.status, {})
    vim.keymap.set("n", "<leader>os", pick, { desc = "OpenCode: select session" })
  end
end

return M
