local M = {}
local target

local function report(message, level)
  vim.notify(message, level or vim.log.levels.INFO, { title = "OpenCode" })
end

local function api(server, method, path, body, done)
  local cmd = { "opencode", "api", method, path }
  if server then
    vim.list_extend(cmd, { "--server", server })
  end
  if body then
    vim.list_extend(cmd, { "--data", vim.json.encode(body) })
  end
  local ok, err = pcall(vim.system, cmd, { text = true, timeout = 15000 }, vim.schedule_wrap(function(result)
    if result.code ~= 0 then
      return report("API: " .. vim.trim(result.stderr or "") .. " (use <leader>os to reconnect)", vim.log.levels.ERROR)
    end
    local valid, response = pcall(vim.json.decode, result.stdout)
    if not valid or type(response) ~= "table" then
      return report("Unexpected OpenCode API response", vim.log.levels.ERROR)
    end
    done(response)
  end))
  if not ok then
    report(tostring(err), vim.log.levels.ERROR)
  end
end

local function label(session)
  return ("%s  [%s]  %s"):format(session.title, vim.fn.fnamemodify(session.location.directory, ":~"), session.id:sub(-6))
end

function M.status()
  report(target and label(target) or "No session selected. Use <leader>os")
end

function M.pick(done)
  local server = vim.env.OPENCODE_NVIM_SERVER
  local root = vim.fs.root(0, ".git") or vim.fn.getcwd()
  local function page(cursor)
    local path = "/api/session?limit=100&parentID=null&archived=false"
    if cursor then
      path = path .. "&cursor=" .. vim.uri_encode(cursor)
    end
    api(server, "GET", path, nil, function(response)
      local items, others = {}, {}
      for _, session in ipairs(response.data or {}) do
        table.insert(session.location.directory == root and items or others, session)
      end
      vim.list_extend(items, others)
      if #items == 0 then
        return report("No sessions found. Open a session in OpenCode first.", vim.log.levels.WARN)
      end
      local next_page = (response.cursor or {}).next
      if type(next_page) == "string" then
        table.insert(items, { more = true })
      end
      vim.ui.select(items, {
        prompt = "OpenCode session",
        format_item = function(item)
          return item.more and "More sessions…" or label(item)
        end,
      }, function(item)
        if not item then
          return
        end
        if item.more then
          return page(next_page)
        end
        target = item
        target.server = server
        if done then
          done(item)
        else
          M.status()
        end
      end)
    end)
  end
  page()
end

function M.send(file, first, last, lines)
  local function submit(session)
    local path = vim.fs.relpath(session.location.directory, file) or file
    local description = path
    local text = "Neovim file reference: " .. path
    if lines then
      description = path .. ":" .. first .. (last ~= first and "-" .. last or "")
      text = "Neovim selection " .. description .. ":\n" .. table.concat(lines, "\n")
    end
    api(session.server, "POST", "/api/session/" .. session.id .. "/synthetic", {
      text = text,
      description = description,
      resume = false,
    }, function()
      report("Added " .. description .. " → " .. session.title)
    end)
  end
  if target then
    submit(target)
  else
    M.pick(submit)
  end
end

return M
