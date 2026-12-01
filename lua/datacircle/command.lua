-- :Datacircle and its completion.

local M = {}

local SUBCOMMANDS = { "apis", "best", "plans", "provider", "pick" }
local PLAN_KEYS = { "api", "sort", "limit", "offset" }
local SORTS = { "score", "provider", "price" }

local USAGE = [[
:Datacircle apis [words]                 every GTM API, with its best plan
:Datacircle best <api> [limit]           who is best for an API
:Datacircle plans [words] [api=<api>] [sort=score|provider|price] [limit=<n>] [offset=<n>]
:Datacircle provider <provider>          one provider's rank and plans on each API
:Datacircle pick                         pick an API, then see who is best for it]]

-- The words of a command line, and its key=value options apart.
local function split(fargs)
  local words, options = {}, {}
  for _, arg in ipairs(fargs) do
    local key, value = arg:match("^(%a+)=(.*)$")
    if key then options[key:lower()] = value else table.insert(words, arg) end
  end
  return words, options
end

local function fail(message)
  vim.notify(message, vim.log.levels.ERROR, { title = "datacircle" })
end

---@param fargs string[]
function M.run(fargs)
  local datacircle = require("datacircle")
  local sub = table.remove(fargs, 1) or "apis"
  local words, options = split(fargs)
  if sub == "apis" then
    return datacircle.show("apis", { words = table.concat(words, " ") })
  elseif sub == "best" then
    local limit = options.limit
    if not limit and #words > 1 and tonumber(words[#words]) then limit = table.remove(words) end
    if #words == 0 then return fail("Which API? :Datacircle best <api>, as :Datacircle best email-finder") end
    return datacircle.show("best", { api = table.concat(words, " "), limit = tonumber(limit) })
  elseif sub == "plans" then
    for key in pairs(options) do
      if not vim.tbl_contains(PLAN_KEYS, key) and key ~= "query" then
        return fail(("plans takes api=, sort=, limit= and offset=, not %s="):format(key))
      end
    end
    local query = #words > 0 and table.concat(words, " ") or options.query
    return datacircle.show("plans", { query = query, api = options.api, sort = options.sort, limit = tonumber(options.limit),
      offset = tonumber(options.offset) })
  elseif sub == "provider" then
    if #words == 0 then return fail("Which provider? :Datacircle provider <provider>, as :Datacircle provider bright-data") end
    return datacircle.show("provider", { provider = table.concat(words, " ") })
  elseif sub == "pick" then
    return datacircle.pick()
  end
  fail(("No command %s. Use:\n%s"):format(sub, USAGE))
end

local function starting(list, lead)
  return vim.tbl_filter(function(item) return vim.startswith(item, lead) end, list)
end

---@param lead string
---@param line string
function M.complete(lead, line)
  local args = vim.split((line:gsub("^%s*%S+%s*", "")), "%s+", { trimempty = false })
  if #args <= 1 then return starting(SUBCOMMANDS, lead) end
  local sub = args[1]
  if sub == "best" and #args == 2 then return starting(require("datacircle").slugs(), lead) end
  if sub == "plans" then
    local key, value = lead:match("^(%a+)=(.*)$")
    if key == "api" then
      return vim.tbl_map(function(slug) return "api=" .. slug end, starting(require("datacircle").slugs(), value))
    elseif key == "sort" then
      return vim.tbl_map(function(sort) return "sort=" .. sort end, starting(SORTS, value))
    end
    return starting(vim.tbl_map(function(k) return k .. "=" end, PLAN_KEYS), lead)
  end
  return {}
end

return M
