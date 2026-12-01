-- The test Neovim: this plugin on its runtimepath, as a plugin manager puts it, nothing of the user's.
local root = vim.fn.fnamemodify(debug.getinfo(1, "S").source:sub(2), ":p:h:h")
vim.opt.runtimepath:prepend(root)
vim.opt.swapfile = false
vim.cmd("runtime plugin/datacircle.lua")
