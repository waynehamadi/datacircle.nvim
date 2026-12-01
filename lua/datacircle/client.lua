-- The calls to Datacircle's open API, https://api.datacircle.dev/v1 (its spec: https://api.datacircle.dev/v1/openapi.json).
-- Each call runs curl in the background, so the editor never waits on it.

local M = {}

M.VERSION = "0.1.0"

local function encode(value)
  return (tostring(value):gsub("[^%w%-%._~]", function(c) return string.format("%%%02X", string.byte(c)) end))
end
M.encode = encode

---@param query table<string, string|number|nil>|nil
local function search(query)
  local keys = vim.tbl_keys(query or {})
  table.sort(keys)
  local parts = {}
  for _, key in ipairs(keys) do
    local value = query[key]
    if value ~= nil and value ~= "" then table.insert(parts, key .. "=" .. encode(value)) end
  end
  return #parts > 0 and ("?" .. table.concat(parts, "&")) or ""
end

-- Retry-After from the headers curl wrote, in seconds.
local function retry_after(file)
  local ok, lines = pcall(vim.fn.readfile, file)
  if not ok then return nil end
  for _, line in ipairs(lines) do
    local value = line:match("^[Rr]etry%-[Aa]fter:%s*(%d+)")
    if value then return tonumber(value) end
  end
end

---Calls one path and gives its JSON to `done(answer)`, or `done(nil, err)`: `err.status` is the API's 4xx and `err.message` its own
---words; a call that failed (no answer, a 5xx) has no status. A 429 is waited for once, as its Retry-After says.
---@param config { base_url: string, timeout: integer }
---@param path string
---@param query table<string, string|number|nil>|nil
---@param done fun(answer: any, err: { status?: integer, message: string }|nil)
---@param attempt? integer
function M.get(config, path, query, done, attempt)
  local url = config.base_url:gsub("/+$", "") .. path .. search(query)
  local headers = vim.fn.tempname()
  local command = {
    "curl", "-sS", "--compressed",
    "--max-time", tostring(config.timeout or 30),
    "-H", "Accept: application/json",
    "-A", "datacircle.nvim/" .. M.VERSION .. " (+https://github.com/waynehamadi/datacircle.nvim)",
    "-D", headers,
    "-w", "\n%{http_code}",
    url,
  }
  local function finish(answer, err)
    vim.schedule(function() done(answer, err) end)
  end
  local ok, started = pcall(vim.system, command, { text = true }, function(out)
    vim.schedule(function()
      local wait = retry_after(headers)
      os.remove(headers)
      local body, status = (out.stdout or ""):match("^(.*)\n(%d%d%d)$")
      status = tonumber(status)
      if out.code ~= 0 or not status or status == 0 then
        local why = vim.trim(out.stderr or "")
        return done(nil, { message = "Could not reach Datacircle's API: " .. (why ~= "" and why or ("curl exited " .. out.code)) })
      end
      if status == 429 then
        if not wait or wait < 1 or wait > 60 then wait = 60 end
        if (attempt or 0) == 0 then
          return vim.defer_fn(function() M.get(config, path, query, done, 1) end, wait * 1000)
        end
        return done(nil, { status = 429,
          message = ("Datacircle's API takes 60 calls a minute from one address: try again in %d s"):format(wait) })
      end
      local decoded, answer = pcall(vim.json.decode, body, { luanil = { object = true, array = true } })
      if status >= 400 and status < 500 then
        local words = decoded and type(answer) == "table" and type(answer.error) == "string" and answer.error
        return done(nil, { status = status, message = words or ("Datacircle's API answered HTTP " .. status) })
      end
      if status >= 300 or not decoded then
        return done(nil, { message = "Datacircle's API answered HTTP " .. status })
      end
      done(answer)
    end)
  end)
  if not ok then
    -- No curl on this machine: said as the call's error.
    os.remove(headers)
    finish(nil, { message = "datacircle.nvim needs curl: " .. tostring(started) })
  end
end

---The same call, waited for: for :checkhealth and completion, never for a command.
---@return any answer, { status?: integer, message: string }|nil err
function M.wait(config, path, query, ms)
  local answer, err, finished = nil, nil, false
  M.get(config, path, query, function(a, e) answer, err, finished = a, e, true end)
  if not vim.wait(ms or 10000, function() return finished end, 20) then
    return nil, { message = "Datacircle's API did not answer in " .. math.floor((ms or 10000) / 1000) .. " s" }
  end
  return answer, err
end

return M
