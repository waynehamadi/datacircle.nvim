-- :checkhealth datacircle

local M = {}

function M.check()
  vim.health.start("datacircle.nvim")
  if vim.fn.has("nvim-0.10") == 1 then
    vim.health.ok("Neovim " .. tostring(vim.version()))
  else
    vim.health.error("Neovim 0.10 or later is needed")
  end
  if vim.fn.executable("curl") == 1 then
    vim.health.ok("curl found")
  else
    return vim.health.error("curl not found", { "datacircle.nvim calls the API with curl: install it" })
  end
  local datacircle = require("datacircle")
  local apis, err = require("datacircle.client").wait(datacircle.config, "/apis", nil, (datacircle.config.timeout or 30) * 1000)
  if err then
    vim.health.error(("%s answered no list of APIs: %s"):format(datacircle.config.base_url, err.message))
  else
    vim.health.ok(("%s answered: %d APIs"):format(datacircle.config.base_url, #apis))
  end
end

return M
