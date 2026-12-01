-- The tables :Datacircle shows: one buffer a call, its page on datacircle.dev under it.

local datacircle = require("datacircle")

local M = {}

local ns = vim.api.nvim_create_namespace("datacircle")

for name, link in pairs({
  DatacircleTitle = "Title",
  DatacircleHeader = "Statement",
  DatacircleSlug = "Identifier",
  DatacircleScore = "Number",
  DatacircleLink = "Underlined",
  DatacircleMuted = "Comment",
  DatacircleError = "ErrorMsg",
}) do
  vim.api.nvim_set_hl(0, name, { link = link, default = true })
end

-- What each buffer shows and what each of its rows leads to, by buffer.
local shown = {}

local function rank(value) return value and ("#" .. value) or "" end

local function score(value) return value and ("%.1f"):format(value) or "" end

local function money(value)
  if not value then return "" end
  if value == 0 then return "$0" end
  return value < 0.01 and ("$%.4f"):format(value) or ("$%.2f"):format(value)
end

local function amount(value, currency)
  local n = ("%.2f"):format(value)
  local sign = ({ USD = "$", EUR = "€", GBP = "£" })[currency or "USD"]
  return sign and (sign .. n) or (n .. " " .. currency)
end

-- A plan's price as the sheet on datacircle.dev writes it: "$39.00/month", "€99.00/year", "$468.00/15 months".
local function price(plan)
  local billing, pay, months = plan.billing, plan.pay, plan.termMonths
  if billing == "contact" then return "on request" end
  if billing == "free" then return "free" end
  if billing == "on-demand" then return "pay as you go" end
  if not pay then return billing == "one-time" and "pay first" or "" end
  local s = amount(pay, plan.currency)
  if billing == "one-time" then return s .. " pay first" end
  if months == 1 then return s .. "/month" end
  if months == 12 then return s .. "/year" end
  if months and months > 1 then return ("%s/%d months"):format(s, months) end
  return s
end

local function plan_name(provider, plan)
  if not plan or plan == "" then return provider or "" end
  return (provider or "") .. ": " .. plan
end

-- The buffer of one call, made once and found again by its name.
local function buffer(name)
  local buf = vim.fn.bufnr(name)
  if buf == -1 or not vim.api.nvim_buf_is_valid(buf) then
    buf = vim.api.nvim_create_buf(false, true)
    vim.api.nvim_buf_set_name(buf, name)
  end
  vim.bo[buf].buftype = "nofile"
  vim.bo[buf].bufhidden = "hide"
  vim.bo[buf].swapfile = false
  vim.bo[buf].filetype = "datacircle"
  return buf
end

-- A window of ours in this tab, or a new one where the config opens tables.
local function window(buf)
  for _, win in ipairs(vim.api.nvim_tabpage_list_wins(0)) do
    if vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "datacircle" then
      vim.api.nvim_set_current_win(win)
      vim.api.nvim_win_set_buf(win, buf)
      return win
    end
  end
  local open = datacircle.config.open
  if open == "vsplit" then
    vim.cmd("botright vsplit")
  elseif open == "tab" then
    vim.cmd("tab split")
  elseif open ~= "current" then
    vim.cmd("botright split")
  end
  local win = vim.api.nvim_get_current_win()
  vim.api.nvim_win_set_buf(win, buf)
  return win
end

-- Writes lines into the buffer, each a list of { text, highlight } parts, or a table of columns.
local function write(buf, parts)
  local lines, marks = {}, {}
  for _, line in ipairs(parts) do
    local text, col = {}, 0
    for _, part in ipairs(line) do
      table.insert(text, part[1])
      if part[2] and #part[1] > 0 then table.insert(marks, { #lines, col, col + #part[1], part[2] }) end
      col = col + #part[1]
    end
    -- A row whose last cells are empty ends on the last cell it has.
    table.insert(lines, (table.concat(text):gsub("%s+$", "")))
  end
  vim.bo[buf].modifiable = true
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  vim.bo[buf].modified = false
  vim.api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for _, mark in ipairs(marks) do
    vim.api.nvim_buf_set_extmark(buf, ns, mark[1], mark[2], { end_col = mark[3], hl_group = mark[4] })
  end
end

-- A table's lines: its header, then a row a line, each column as wide as its widest cell, two spaces between.
local function columns(header, rows, highlights)
  local widths = {}
  for i, cell in ipairs(header) do widths[i] = vim.fn.strdisplaywidth(cell) end
  for _, row in ipairs(rows) do
    for i, cell in ipairs(row) do widths[i] = math.max(widths[i] or 0, vim.fn.strdisplaywidth(cell)) end
  end
  local function line(cells, hl_of)
    local parts = {}
    for i, cell in ipairs(cells) do
      local pad = i < #cells and string.rep(" ", widths[i] - vim.fn.strdisplaywidth(cell) + 2) or ""
      table.insert(parts, { cell, hl_of(i) })
      if pad ~= "" then table.insert(parts, { pad }) end
    end
    return parts
  end
  local lines = { line(header, function() return "DatacircleHeader" end) }
  for _, row in ipairs(rows) do
    table.insert(lines, line(row, function(i) return highlights[i] end))
  end
  return lines
end

local function words_of(text)
  local words = {}
  for word in (text or ""):lower():gmatch("%S+") do table.insert(words, word) end
  return words
end

-- The lines and row actions of each kind of table, from the API's answer.
local render = {}

function render.apis(answer, args)
  local words, rows, leads, found = words_of(args.words), {}, {}, 0
  for _, api in ipairs(answer) do
    local name = ((api.api or "") .. " " .. (api.slug or "")):lower()
    local all = true
    for _, word in ipairs(words) do
      if not name:find(word, 1, true) then all = false end
    end
    if all then
      found = found + 1
      local best = api.best or {}
      table.insert(rows, { api.api or "", api.slug or "", tostring(api.plans or ""), tostring(api.providers or ""),
        plan_name(best.provider, best.plan), score(best.score), money(best.perThousand) })
      table.insert(leads, { kind = "best", args = { api = api.slug }, page = api.bestPage })
    end
  end
  local title = #words > 0 and ("GTM APIs whose name holds “%s”"):format(args.words) or "Every GTM API on Datacircle"
  local summary = #words > 0 and ("%d of %d APIs"):format(found, #answer) or ("%d APIs"):format(#answer)
  return {
    title = title,
    header = { "API", "SLUG", "PLANS", "PROVIDERS", "BEST PLAN", "SCORE", "PER 1,000" },
    highlights = { nil, "DatacircleSlug", nil, nil, nil, "DatacircleScore" },
    rows = rows, leads = leads,
    summary = summary,
    page = "https://datacircle.dev",
    keys = "<CR> who is best for the API · o its page on datacircle.dev · q close",
  }
end

function render.best(answer, args)
  local rows, leads = {}, {}
  for _, plan in ipairs(answer.plans or {}) do
    table.insert(rows, { rank(plan.rank), plan.provider or "", plan.plan or "", score(plan.score), money(plan.perThousand), price(plan) })
    table.insert(leads, { kind = "provider", args = { provider = plan.provider }, page = plan.page })
  end
  return {
    title = "Who is best for " .. (answer.api or args.api),
    header = { "RANK", "PROVIDER", "PLAN", "SCORE", "PER 1,000", "PRICE" },
    highlights = { "DatacircleScore", nil, nil, "DatacircleScore" },
    rows = rows, leads = leads,
    summary = ("Showing %d of %d plans"):format(#rows, answer.total or #rows),
    page = answer.bestPage or "https://datacircle.dev",
    keys = "<CR> the provider on every API · o the plan's page · q close",
  }
end

local SORTS = { score = "best first", provider = "A to Z", price = "lowest price per 1,000 first" }

function render.plans(answer, args)
  local rows, leads = {}, {}
  for _, plan in ipairs(answer.plans or {}) do
    table.insert(rows, { plan.api or "", plan.provider or "", plan.plan or "", rank(plan.rank), score(plan.score),
      money(plan.perThousand), price(plan) })
    table.insert(leads, { kind = "provider", args = { provider = plan.provider }, page = plan.page })
  end
  local title = { "Plans" }
  if args.query and args.query ~= "" then table.insert(title, ("matching “%s”"):format(args.query)) end
  if args.api and args.api ~= "" then table.insert(title, "on " .. (answer.plans and answer.plans[1] and answer.plans[1].api or args.api)) end
  table.insert(title, "· " .. (SORTS[args.sort or "score"] or args.sort))
  local offset, total = answer.offset or 0, answer.total or #rows
  local summary = #rows == 0 and ("No plan of %d found"):format(total)
    or ("Showing %d to %d of %d plans"):format(offset + 1, offset + #rows, total)
  return {
    title = table.concat(title, " "),
    header = { "API", "PROVIDER", "PLAN", "RANK", "SCORE", "PER 1,000", "PRICE" },
    highlights = { nil, nil, nil, "DatacircleScore", "DatacircleScore" },
    rows = rows, leads = leads,
    summary = summary,
    page = answer.bestPage or answer.sheetPage or "https://datacircle.dev",
    keys = "<CR> the provider on every API · o the plan's page · ]] next plans · [[ plans before · q close",
    more = offset + #rows < total and { offset = offset + #rows } or nil,
    less = offset > 0 and { offset = math.max(0, offset - (tonumber(args.limit) or datacircle.config.limit)) } or nil,
  }
end

function render.provider(answer)
  local rows, leads = {}, {}
  for _, api in ipairs(answer.apis or {}) do
    for _, plan in ipairs(api.plans or {}) do
      table.insert(rows, { api.api or "", api.slug or "", rank(api.rank), plan.plan or "", score(plan.score), money(plan.perThousand),
        price(plan) })
      table.insert(leads, { kind = "best", args = { api = api.slug }, page = plan.page or api.bestPage })
    end
  end
  return {
    title = ("%s on %d APIs (%s)"):format(answer.provider or "", #(answer.apis or {}), answer.website or ""),
    header = { "API", "SLUG", "RANK", "PLAN", "SCORE", "PER 1,000", "PRICE" },
    highlights = { nil, "DatacircleSlug", "DatacircleScore", nil, "DatacircleScore" },
    rows = rows, leads = leads,
    summary = ("%d plans on %d APIs"):format(#rows, #(answer.apis or {})),
    page = "https://datacircle.dev",
    keys = "<CR> who is best for that API · o the plan's page · q close",
  }
end

-- Each kind's call, its arguments as :Datacircle and the Lua API take them.
local function call(kind, args, done)
  if kind == "apis" then return datacircle.apis(done) end
  if kind == "best" then return datacircle.best(args.api, { limit = args.limit or datacircle.config.limit }, done) end
  if kind == "plans" then
    return datacircle.plans({ api = args.api, query = args.query, sort = args.sort, limit = args.limit or datacircle.config.limit,
      offset = args.offset }, done)
  end
  if kind == "provider" then return datacircle.provider(args.provider, done) end
  done(nil, { message = "No such table: " .. tostring(kind) })
end

local function name_of(kind, args)
  local bits = { "datacircle://" .. kind }
  for _, key in ipairs({ "words", "api", "provider", "query", "sort", "limit", "offset" }) do
    if args[key] and args[key] ~= "" then table.insert(bits, key .. "=" .. tostring(args[key])) end
  end
  return table.concat(bits, "/")
end

local function keymaps(buf)
  local function map(lhs, fn, desc) vim.keymap.set("n", lhs, fn, { buffer = buf, nowait = true, silent = true, desc = desc }) end
  local function lead()
    local state = shown[buf]
    return state and state.leads[vim.api.nvim_win_get_cursor(0)[1]]
  end
  map("<CR>", function()
    local row = lead()
    if row then M.show(row.kind, row.args) end
  end, "datacircle: the row's next table")
  map("o", function()
    local row = lead()
    local page = row and row.page or (shown[buf] and shown[buf].page)
    if page then vim.ui.open(page) end
  end, "datacircle: open the row's page on datacircle.dev")
  map("]]", function()
    local state = shown[buf]
    if state and state.more then M.show(state.kind, vim.tbl_extend("force", state.args, state.more)) end
  end, "datacircle: the next plans")
  map("[[", function()
    local state = shown[buf]
    if state and state.less then M.show(state.kind, vim.tbl_extend("force", state.args, state.less)) end
  end, "datacircle: the plans before")
  map("R", function()
    local state = shown[buf]
    if state then M.show(state.kind, state.args) end
  end, "datacircle: call the API again")
  map("q", function()
    if #vim.api.nvim_tabpage_list_wins(0) > 1 then vim.cmd("close") else vim.cmd("bdelete") end
  end, "datacircle: close")
end

---Calls the API and shows its answer as a table in a buffer of its own.
---@param kind "apis"|"best"|"plans"|"provider"
---@param args table
---@param after? fun(buf: integer, err: table|nil) Called once the table is written (the tests' hook)
function M.show(kind, args, after)
  local buf = buffer(name_of(kind, args))
  local win = window(buf)
  vim.wo[win].wrap = false
  vim.wo[win].cursorline = true
  keymaps(buf)
  write(buf, { { { "Asking Datacircle's API…", "DatacircleMuted" } } })
  call(kind, args, function(answer, err)
    if not vim.api.nvim_buf_is_valid(buf) then return end
    if err then
      shown[buf] = { kind = kind, args = args, leads = {} }
      write(buf, { { { err.message, "DatacircleError" } }, {}, { { "R call again · q close", "DatacircleMuted" } } })
      if after then after(buf, err) end
      return
    end
    local view = render[kind](answer, args)
    local lines = { { { view.title, "DatacircleTitle" } }, {} }
    local leads = {}
    if #view.rows > 0 then
      for i, line in ipairs(columns(view.header, view.rows, view.highlights)) do
        table.insert(lines, line)
        if i > 1 then leads[#lines] = view.leads[i - 1] end
      end
      table.insert(lines, {})
    end
    table.insert(lines, { { view.summary } })
    table.insert(lines, { { "From " }, { view.page, "DatacircleLink" } })
    table.insert(lines, {})
    table.insert(lines, { { view.keys, "DatacircleMuted" } })
    shown[buf] = { kind = kind, args = args, leads = leads, page = view.page, more = view.more, less = view.less }
    write(buf, lines)
    for _, w in ipairs(vim.fn.win_findbuf(buf)) do
      vim.api.nvim_win_set_cursor(w, { #view.rows > 0 and 4 or 1, 0 })
    end
    if after then after(buf, nil) end
  end)
end

return M
