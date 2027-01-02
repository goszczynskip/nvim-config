-- Send-only WebSocket for the local Rune client. Only control frames come back.
local ffi = require("ffi")
ffi.cdef("unsigned char *CC_SHA1(const void *, unsigned int, unsigned char *);")
local uv = vim.uv
local M = {}
local server, client, proof

local function accept_key(key)
  local input = key .. "258EAFA5-E914-47DA-95CA-C5AB0DC85B11"
  local digest = ffi.new("unsigned char[20]")
  ffi.C.CC_SHA1(input, #input, digest)
  return vim.base64.encode(ffi.string(digest, 20))
end

local function frame(text)
  local n = #text
  local size = string.char(n % 256)
  if n >= 65536 then
    size = "\127\0\0\0\0"
      .. string.char(math.floor(n / 16777216), math.floor(n / 65536) % 256, math.floor(n / 256) % 256)
      .. size
  elseif n >= 126 then
    size = "\126" .. string.char(math.floor(n / 256)) .. size
  end
  return "\129" .. size .. text
end

local function close(peer)
  if client == peer then
    client = nil
  end
  if peer and not peer:is_closing() then
    peer:close()
  end
end

local function control(peer, buf)
  while #buf >= 2 do
    local head, length = buf:byte(1, 2)
    local opcode = head % 16
    if head < 128 then
      close(peer)
      return ""
    end
    local n = length % 128
    local offset = 2
    if n == 126 then
      if #buf < 4 then
        break
      end
      n = buf:byte(3) * 256 + buf:byte(4)
      offset = 4
    elseif n == 127 then
      if #buf < 10 then
        break
      end
      n, offset = 0, 10
      for i = 3, 10 do
        n = n * 256 + buf:byte(i)
      end
    end
    if n > 1048576 or length < 128 then
      close(peer)
      return ""
    end
    if #buf < offset + 4 + n then
      break
    end
    local bytes = {}
    for i = 1, n do
      bytes[i] = string.char(bit.bxor(buf:byte(offset + 4 + i), buf:byte(offset + 1 + (i - 1) % 4)))
    end
    local data = table.concat(bytes)
    if opcode == 136 then
      peer:read_stop()
      peer:write("\136\0", function()
        close(peer)
      end)
      return ""
    elseif opcode == 137 then
      peer:write(string.char(138, n) .. data)
    end
    buf = buf:sub(offset + 5 + n)
  end
  return buf
end

local function handshake(peer, headers, token)
  local fields = {}
  for name, value in headers:gmatch("\r\n([%w%-]+):[ \t]*([^\r\n]*)") do
    fields[name:lower()] = value
  end
  local key = fields["sec-websocket-key"]
  if
    not headers:match("^GET / HTTP/1%.1\r\n")
    or fields.authorization ~= "Bearer " .. token
    or not key
    or fields["sec-websocket-version"] ~= "13"
    or (fields.upgrade or ""):lower() ~= "websocket"
  then
    close(peer)
    return false
  end
  close(client)
  client = peer
  peer:write(
    "HTTP/1.1 101 Switching Protocols\r\nUpgrade: websocket\r\nConnection: Upgrade\r\nSec-WebSocket-Accept: "
      .. accept_key(key)
      .. "\r\n\r\n"
  )
  peer:write(frame(vim.json.encode({ proof = proof, ready = true })))
  return true
end

local function accept(token)
  local peer = assert(uv.new_tcp())
  if not server:accept(peer) then
    return close(peer)
  end
  local buf, ready = "", false
  vim.defer_fn(function()
    if not ready then
      close(peer)
    end
  end, 3000)
  peer:read_start(function(err, chunk)
    if err or not chunk then
      return close(peer)
    end
    buf = buf .. chunk
    if not ready then
      if #buf > 8192 then
        return close(peer)
      end
      local stop = buf:find("\r\n\r\n", 1, true)
      if not stop then
        return
      end
      ready = handshake(peer, buf:sub(1, stop + 3), token)
      if not ready then
        return
      end
      buf = buf:sub(stop + 4)
    end
    buf = control(peer, buf)
  end)
end

function M.start(path)
  local token = vim.base64.encode(assert(uv.random(32)))
  proof = vim.base64.encode(assert(uv.random(32)))
  server = assert(uv.new_tcp())
  assert(server:bind("127.0.0.1", 0))
  assert(server:listen(8, function(err)
    if not err then
      accept(token)
    end
  end))
  vim.api.nvim_create_autocmd("VimLeavePre", {
    once = true,
    callback = function()
      uv.fs_unlink(path)
      close(client)
      close(server)
    end,
  })
  vim.fn.mkdir(vim.fs.dirname(path), "p", 448)
  local data = vim.json.encode({ port = server:getsockname().port, token = token, proof = proof })
  local fd = assert(uv.fs_open(path .. ".tmp", "wx", 384))
  local written = uv.fs_write(fd, data, 0)
  uv.fs_close(fd)
  assert(written == #data)
  assert(uv.fs_rename(path .. ".tmp", path))
end

function M.connected()
  return client ~= nil
end

function M.send(message)
  local text = vim.json.encode({ proof = proof, payload = message })
  if not client or not client:write(frame(text)) then
    vim.notify("OpenCode Desktop disconnected; reopen IDE", vim.log.levels.ERROR)
  end
end

return M
