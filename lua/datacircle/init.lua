-- datacircle.nvim: find the best GTM APIs from Neovim, with Datacircle's open API (https://api.datacircle.dev/v1). No key, no sign-up.
-- More at https://datacircle.dev

local client = require("datacircle.client")

local M = {}

M.VERSION = client.VERSION

---@class datacircle.Config
---@field base_url string The API's address
---@field timeout integer Seconds a call may take
---@field limit integer Plans a table shows when no limit is given, 1 to 50
---@field open "split"|"vsplit"|"tab"|"current" Where a table opens
M.config = {
  base_url = "https://api.datacircle.dev/v1",
  timeout = 30,
  limit = 10,
  open = "split",
}

---@param opts datacircle.Config|nil
function M.setup(opts)
  M.config = vim.tbl_deep_extend("force", M.config, opts or {})
end

-- The API's rule for a provider's slug: its name in lowercase letters and digits, the rest a hyphen.
function M.slugify(name)
  return (vim.trim(tostring(name or "")):lower():gsub("[^a-z0-9]+", "-"):gsub("^%-+", ""):gsub("%-+$", ""))
end

local function limit_of(value)
  local n = tonumber(value)
  if not n then return nil end
  return math.max(1, math.min(50, math.floor(n)))
end

-- /apis is small and changes once a day at most: kept an hour, for completion and for an API given by its name.
local kept = { at = nil, apis = nil }

---Every API on Datacircle, with its slug, its plans and providers and its best plan: GET /apis.
---@param done fun(apis: table[]|nil, err: { status?: integer, message: string }|nil)
function M.apis(done)
  client.get(M.config, "/apis", nil, function(apis, err)
    if not err and type(apis) == "table" then kept.at, kept.apis = vim.uv.now(), apis end
    done(apis, err)
  end)
end

---The kept list of APIs, or nil when there is none from the last hour.
function M.kept_apis()
  if kept.apis and vim.uv.now() - kept.at < 3600 * 1000 then return kept.apis end
end

---The slugs of every API, waited for once (for completion).
function M.slugs()
  local apis = M.kept_apis()
  if not apis then
    local answer = client.wait(M.config, "/apis", nil, 5000)
    if type(answer) == "table" then
      kept.at, kept.apis = vim.uv.now(), answer
      apis = answer
    end
  end
  return vim.tbl_map(function(api) return api.slug end, apis or {})
end

-- An API given by its slug, its name ("Employee email") or its sheet's slug in other words: its slug.
local function api_slug(api, done)
  api = vim.trim(tostring(api or ""))
  if api:match("^[a-z0-9-]+$") then return done(api) end
  local function find(apis)
    local wanted = api:lower()
    for _, item in ipairs(apis or {}) do
      if (item.api or ""):lower() == wanted or item.slug == M.slugify(api) then return done(item.slug) end
    end
    done(M.slugify(api))
  end
  local apis = M.kept_apis()
  if apis then return find(apis) end
  M.apis(function(answer) find(answer) end)
end

---Who is best for an API, best first: GET /apis/{slug}/best.
---@param api string The API's slug as apis() gives it (email-finder), or its name (Employee email)
---@param opts { limit?: integer }|nil
---@param done fun(answer: table|nil, err: { status?: integer, message: string }|nil)
function M.best(api, opts, done)
  api_slug(api, function(slug)
    if slug == "" then return done(nil, { message = "Which API? Give its slug, as email-finder" }) end
    client.get(M.config, "/apis/" .. client.encode(slug) .. "/best", { limit = limit_of((opts or {}).limit) }, done)
  end)
end

---Searches the plans: GET /plans.
---@param opts { api?: string, query?: string, sort?: "score"|"provider"|"price", limit?: integer, offset?: integer }|nil
---@param done fun(answer: table|nil, err: { status?: integer, message: string }|nil)
function M.plans(opts, done)
  opts = opts or {}
  local offset = tonumber(opts.offset)
  client.get(M.config, "/plans", {
    api = opts.api,
    query = opts.query,
    sort = opts.sort,
    limit = limit_of(opts.limit),
    offset = offset and math.max(0, math.floor(offset)) or nil,
  }, done)
end

---One provider on every API it sells, its rank and plans on each: GET /providers/{slug}.
---@param provider string The provider's slug (bright-data) or its name (Bright Data)
---@param done fun(answer: table|nil, err: { status?: integer, message: string }|nil)
function M.provider(provider, done)
  local slug = M.slugify(provider)
  if slug == "" then return done(nil, { message = "Which provider? Give its name or slug, as bright-data" }) end
  client.get(M.config, "/providers/" .. slug, nil, done)
end

---Shows a table in a buffer of its own, as :Datacircle does.
---@param kind "apis"|"best"|"plans"|"provider"
---@param args table The call's arguments: words (apis), api and limit (best), the plans' options, provider
function M.show(kind, args)
  require("datacircle.view").show(kind, args or {})
end

---Picks an API on vim.ui.select (Telescope's, fzf-lua's or snacks' when they replace it) and shows who is best for it.
function M.pick()
  M.apis(function(apis, err)
    if err then return vim.notify(err.message, vim.log.levels.ERROR, { title = "datacircle" }) end
    vim.ui.select(apis, {
      prompt = "GTM API",
      format_item = function(api)
        local best = api.best and (" · best: " .. api.best.provider .. (api.best.plan and (" " .. api.best.plan) or "")) or ""
        return ("%s (%s)%s"):format(api.api, api.slug, best)
      end,
    }, function(api)
      if api then M.show("best", { api = api.slug }) end
    end)
  end)
end

return M
