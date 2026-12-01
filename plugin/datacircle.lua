if vim.g.loaded_datacircle then return end
vim.g.loaded_datacircle = true

vim.api.nvim_create_user_command("Datacircle", function(opts)
  require("datacircle.command").run(opts.fargs)
end, {
  nargs = "*",
  desc = "Find the best GTM APIs: apis, best, plans, provider, pick",
  complete = function(lead, line) return require("datacircle.command").complete(lead, line) end,
})
