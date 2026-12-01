-- The plugin's tests, as a user runs it: each :Datacircle command, its keys, completion, the Lua API, the picker, :checkhealth.
--   nvim --headless -u tests/init.lua -l tests/run.lua <stand-in's address> <its log file>   (python3 tests/standin.py <port> <log>)
--   nvim --headless -u tests/init.lua -l tests/run.lua live                                  (Datacircle's API itself, some 20 calls)

local base, log = _G.arg[1], _G.arg[2]
local live = base == "live"
local datacircle = require("datacircle")
if not live then datacircle.setup({ base_url = base .. "/v1" }) end

local passed, failed = 0, 0
local function check(name, ok, detail)
  if ok then
    passed = passed + 1
  else
    failed = failed + 1
    io.stdout:write(("FAIL %s%s\n"):format(name, detail and (": " .. vim.inspect(detail)) or ""))
  end
end

local function text() return table.concat(vim.api.nvim_buf_get_lines(0, 0, -1, false), "\n") end
local function has(name, needle) check(name, text():find(needle, 1, true) ~= nil, { wanted = needle, got = text() }) end

-- Waits till the table of the current buffer is written.
local function settled()
  local ok = vim.wait(60000, function()
    local first = vim.api.nvim_buf_get_lines(0, 0, 1, false)[1] or ""
    return vim.bo.filetype == "datacircle" and not first:find("^Asking")
  end, 20)
  check("an answer within 60 s", ok)
end

local requests
local function run(command)
  requests()
  vim.cmd(command)
  settled()
end

local function press(keys)
  requests()
  vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(keys, true, false, true), "x", false)
  settled()
end

-- The rows of a table: the lines between its header (line 3) and the blank line after them.
local function rows()
  local lines, out = vim.api.nvim_buf_get_lines(0, 3, -1, false), {}
  for _, line in ipairs(lines) do
    if line == "" then break end
    table.insert(out, line)
  end
  return out
end

-- The stand-in's log: the requests it took since the last read.
local seen = 0
function requests()
  if live then return {} end
  local lines = vim.fn.readfile(log)
  local out = vim.tbl_map(vim.json.decode, vim.list_slice(lines, seen + 1))
  seen = #lines
  return out
end

local opened, notified = {}, {}
vim.ui.open = function(url) table.insert(opened, url) end
local notify = vim.notify
vim.notify = function(message, level) table.insert(notified, { message = message, level = level }) end

local function windows() return #vim.api.nvim_tabpage_list_wins(0) end

if not live then
  -- :Datacircle with no word: every API.
  requests()
  run("Datacircle")
  check("buffer name", vim.api.nvim_buf_get_name(0) == "datacircle://apis", vim.api.nvim_buf_get_name(0))
  check("not modifiable", vim.bo.modifiable == false)
  has("apis title", "Every GTM API on Datacircle")
  has("apis header", "API               SLUG                   PLANS  PROVIDERS  BEST PLAN                SCORE  PER 1,000\n")
  has("apis row", "Employee email    email-finder           5469   361        GetProspect: Growth 50k  84.1   $7.98\n")
  has("apis row with no best plan", "Company profile   linkedin-company-data  1200   90\n")
  has("apis summary", "3 APIs\nFrom https://datacircle.dev")
  check("apis rows", #rows() == 3, rows())
  local r = requests()
  check("one call of /apis", #r == 1 and r[1].path == "/v1/apis", r)
  check("gzip asked", r[1] and r[1].gzip and r[1].gzip:find("gzip"), r[1])
  check("its user agent", r[1] and r[1].agent:find("^datacircle.nvim/0.1.0"), r[1])
  check("cursor on the first row", vim.api.nvim_win_get_cursor(0)[1] == 4)

  run("Datacircle apis email")
  check("apis matched", #rows() == 2, rows())
  has("apis matched summary", "2 of 3 APIs")
  has("apis matched title", "GTM APIs whose name holds “email”")
  local wins = windows()

  -- <CR> on an API: who is best for it, in the same window.
  press("<CR>")
  has("best from apis", "Who is best for Employee email")
  check("same window", windows() == wins, windows())
  r = requests()
  check("best called with the default limit", #r == 1 and r[1].path == "/v1/apis/email-finder/best" and r[1].query.limit == "10", r)

  run("Datacircle best email-finder 2")
  r = requests()
  check("best's limit", r[1] and r[1].query.limit == "2", r)
  check("best rows", #rows() == 2, rows())
  has("best header", "RANK  PROVIDER     PLAN        SCORE  PER 1,000  PRICE")
  has("best row 1", "#1    GetProspect  Growth 50k  84.1   $7.98      $399.00/month")
  has("best row 2", "#2    WizLeads     Cartel      78.2   $4.49      $449.00/3 months")
  has("best summary", "Showing 2 of 5469 plans\nFrom https://datacircle.dev/best-email-finder-api")

  -- o: the plan's page.
  vim.api.nvim_win_set_cursor(0, { 4, 0 })
  vim.api.nvim_feedkeys("o", "x", false)
  check("o opens the plan's page", opened[#opened] == "https://datacircle.dev/find-email-apis/getprospect/growth-50k", opened)
  vim.api.nvim_win_set_cursor(0, { 1, 0 })
  vim.api.nvim_feedkeys("o", "x", false)
  check("o off a row opens the table's page", opened[#opened] == "https://datacircle.dev/best-email-finder-api", opened)

  -- <CR> on a plan: its provider, here one the stand-in doesn't know: the API's words.
  vim.api.nvim_win_set_cursor(0, { 5, 0 })
  press("<CR>")
  r = requests()
  check("provider from best", r[1] and r[1].path == "/v1/providers/wizleads", r)
  has("a 404's words", "no provider has the slug wizleads: find one by name at /v1/plans?query=<its name>, each plan's provider")

  run("Datacircle best Employee email")
  r = requests()
  check("an API by its name: its slug", #r == 1 and r[1].path == "/v1/apis/email-finder/best", r)
  run("Datacircle best email finder 1")
  r = requests()
  check("an API's slug in words", r[1] and r[1].path == "/v1/apis/email-finder/best" and r[1].query.limit == "1", r)

  run("Datacircle best nope")
  has("unknown API", "no API has the slug nope")
  check("not the list of slugs", not text():find("linkedin-company-data", 1, true))

  run("Datacircle plans")
  r = requests()
  check("plans with the default limit and no sort", r[1] and r[1].query.limit == "10" and r[1].query.sort == nil, r)
  has("plans title", "Plans · best first")
  has("plans on request", "Bright Data  Enterprise                          on request")
  has("plans free in euros", "Hunter       Free        #40   50.0   $0         free")
  has("plans summary", "Showing 1 to 4 of 4 plans\nFrom https://datacircle.dev")

  run("Datacircle plans api=email-finder sort=price limit=2")
  r = requests()
  check("plans' options", r[1] and r[1].query.api == "email-finder" and r[1].query.sort == "price" and r[1].query.limit == "2", r)
  has("plans' title", "Plans on Employee email · lowest price per 1,000 first")
  has("plans page 1", "Showing 1 to 2 of 4 plans\nFrom https://datacircle.dev/best-email-finder-api")
  press("]]")
  r = requests()
  check("]] asks the next plans", r[1] and r[1].query.offset == "2" and r[1].query.limit == "2" and r[1].query.sort == "price", r)
  has("plans page 2", "Showing 3 to 4 of 4 plans")
  press("]]")
  check("]] at the end asks nothing", #requests() == 0)
  press("[[")
  r = requests()
  check("[[ asks the plans before", r[1] and r[1].query.offset == "0", r)
  has("plans page 1 again", "Showing 1 to 2 of 4 plans")

  run("Datacircle plans hunter")
  r = requests()
  check("plans' words", r[1] and r[1].query.query == "hunter", r)
  has("plans matching", "Plans matching “hunter” · best first")
  run("Datacircle plans zzz")
  has("no plan", "No plan of 0 found")

  run("Datacircle plans sort=bad")
  has("a 400's words", "sort must be one of: score, provider, price")

  vim.cmd("Datacircle plans foo=1")
  check("an unknown option", notified[#notified] and notified[#notified].message:find("not foo=", 1, true), notified)
  vim.cmd("Datacircle nope")
  check("an unknown command", notified[#notified] and notified[#notified].message:find("No command nope", 1, true), notified)
  vim.cmd("Datacircle best")
  check("best with no API", notified[#notified] and notified[#notified].message:find("Which API?", 1, true), notified)

  run("Datacircle provider Bright Data")
  r = requests()
  check("a provider by its name", r[1] and r[1].path == "/v1/providers/bright-data", r)
  has("provider title", "Bright Data on 2 APIs (https://brightdata.com)")
  has("provider row", "Employee email   email-finder           #3    Scale       61.0   $1.30      $499.00/month")
  has("provider yearly", "Company profile  linkedin-company-data        Enterprise                    $1200.00/year")
  has("provider summary", "3 plans on 2 APIs")
  vim.api.nvim_win_set_cursor(0, { 6, 0 })
  press("<CR>")
  r = requests()
  check("<CR> on a provider's API: who is best for it", r[1] and r[1].path == "/v1/apis/linkedin-company-data/best", r)

  -- A 429: waited for as its Retry-After says, once.
  local started = vim.uv.now()
  run("Datacircle provider slow")
  r = requests()
  check("429 then the answer", #r == 2 and r[2].path == "/v1/providers/slow", r)
  check("waited Retry-After's second", vim.uv.now() - started >= 1000, vim.uv.now() - started)
  has("the answer after a 429", "Bright Data on 2 APIs")
  run("Datacircle provider busy")
  check("a second 429 is said", #requests() == 2)
  has("a second 429's words", "Datacircle's API takes 60 calls a minute from one address: try again in 1 s")

  -- R calls again.
  run("Datacircle apis")
  press("R")
  check("R calls again", #requests() == 1)

  -- Completion.
  check("complete commands", vim.deep_equal(vim.fn.getcompletion("Datacircle ", "cmdline"), { "apis", "best", "plans", "provider", "pick" }),
    vim.fn.getcompletion("Datacircle ", "cmdline"))
  check("complete an API", vim.deep_equal(vim.fn.getcompletion("Datacircle best email-", "cmdline"), { "email-finder", "email-verification" }),
    vim.fn.getcompletion("Datacircle best email-", "cmdline"))
  check("complete plans' options", vim.deep_equal(vim.fn.getcompletion("Datacircle plans hunter ", "cmdline"),
    { "api=", "sort=", "limit=", "offset=" }), vim.fn.getcompletion("Datacircle plans hunter ", "cmdline"))
  check("complete sort=", vim.deep_equal(vim.fn.getcompletion("Datacircle plans sort=p", "cmdline"), { "sort=provider", "sort=price" }),
    vim.fn.getcompletion("Datacircle plans sort=p", "cmdline"))
  check("complete api=", vim.deep_equal(vim.fn.getcompletion("Datacircle plans api=linked", "cmdline"), { "api=linkedin-company-data" }),
    vim.fn.getcompletion("Datacircle plans api=linked", "cmdline"))

  -- q closes the table's window.
  wins = windows()
  vim.api.nvim_feedkeys("q", "x", false)
  check("q closes", windows() == wins - 1, windows())

  -- Where a table opens.
  datacircle.setup({ open = "vsplit" })
  run("Datacircle apis")
  check("vsplit", vim.fn.winlayout()[1] == "row", vim.fn.winlayout())
  vim.cmd("close")
  datacircle.setup({ open = "tab" })
  local tabs = #vim.api.nvim_list_tabpages()
  run("Datacircle apis")
  check("tab", #vim.api.nvim_list_tabpages() == tabs + 1)
  vim.cmd("tabclose")
  datacircle.setup({ open = "split" })

  -- The API down, and a 5xx.
  datacircle.setup({ base_url = "http://127.0.0.1:9/v1", timeout = 5 })
  run("Datacircle apis")
  has("the API down", "Could not reach Datacircle's API: ")
  datacircle.setup({ base_url = base, timeout = 30 })
  local answer, err = require("datacircle.client").wait(datacircle.config, "/broken", nil, 10000)
  check("a 5xx", answer == nil and err and err.message == "Datacircle's API answered HTTP 500" and err.status == nil, err)
  datacircle.setup({ base_url = base .. "/v1" })
  requests()
end

-- What follows runs on the stand-in and live alike.
local function waited(fn)
  local result, finished = nil, false
  fn(function(a, e) result, finished = { a, e }, true end)
  vim.wait(60000, function() return finished end, 20)
  return result and result[1], result and result[2]
end

local apis, err = waited(datacircle.apis)
check("Lua apis()", not err and #apis >= (live and 100 or 3), err)
local best = waited(function(done) datacircle.best("email-finder", { limit = 2 }, done) end)
check("Lua best()", best and #best.plans == 2 and best.plans[1].rank == 1, best and best.plans)
local plans = waited(function(done) datacircle.plans({ api = "email-finder", query = "hunter", sort = "price", limit = 3 }, done) end)
check("Lua plans()", plans and plans.total >= 1 and plans.plans[1].provider:lower():find("hunter"), plans and plans.total)
local provider = waited(function(done) datacircle.provider("Bright Data", done) end)
check("Lua provider()", provider and provider.slug == "bright-data", provider and provider.slug)
local _, nope = waited(function(done) datacircle.best("nope", nil, done) end)
check("Lua error", nope and nope.status == 404 and nope.message == "no API has the slug nope", nope)

-- The picker: vim.ui.select, as Telescope's, fzf-lua's or snacks' replace it, its second API picked.
local offered
vim.ui.select = function(items, opts, on_choice)
  offered = { items = items, label = opts.format_item(items[2]) }
  on_choice(items[2])
end
vim.cmd("Datacircle pick")
vim.wait(60000, function() return offered ~= nil end, 20)
settled()
check("pick offers every API", offered and #offered.items == #apis, offered and #offered.items)
check("pick's label", offered and offered.label:find(offered.items[2].slug, 1, true), offered and offered.label)
has("pick shows who is best", "Who is best for " .. (offered and offered.items[2].api or "?"))
requests()

if live then
  run("Datacircle apis")
  check("live apis", #rows() >= 100, #rows())
  has("live apis' page", "From https://datacircle.dev")
  run("Datacircle best email-finder 5")
  check("live best", #rows() == 5, rows())
  has("live best's page", "From https://datacircle.dev/best-email-finder-api")
  check("live best's first row", rows()[1]:find("^#1 "), rows()[1])
  press("<CR>")
  has("live <CR> to its provider", " APIs (http")
  run("Datacircle best Employee email 3")
  has("live best by name", "Who is best for Employee email")
  run("Datacircle plans apollo sort=price limit=3")
  has("live plans", "Showing 1 to 3 of ")
  press("]]")
  has("live next plans", "Showing 4 to 6 of ")
  run("Datacircle provider bright-data")
  has("live provider", "Bright Data on ")
  run("Datacircle best nope")
  has("live 404", "no API has the slug nope")
  local slugs = vim.fn.getcompletion("Datacircle best email-f", "cmdline")
  check("live completion", vim.tbl_contains(slugs, "email-finder"), slugs)
end

-- :checkhealth datacircle
vim.cmd("checkhealth datacircle")
local health = text()
check("checkhealth curl", health:find("curl found", 1, true), health)
check("checkhealth answered", health:find("answered: %d+ APIs"), health)

-- :help, once its tags are made as a plugin manager makes them.
local doc = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h") .. "/doc"
vim.cmd("helptags " .. vim.fn.fnameescape(doc))
local ok, why = pcall(vim.cmd, "help :Datacircle")
check(":help :Datacircle", ok and vim.bo.filetype == "help", why)
ok, why = pcall(vim.cmd, "help datacircle-lua")
check(":help datacircle-lua", ok, why)

vim.notify = notify
io.stdout:write(("%s, Neovim %s: %d passed, %d failed\n"):format(live and "live" or "stand-in", tostring(vim.version()), passed, failed))
vim.cmd(failed == 0 and "qall!" or "cquit!")
