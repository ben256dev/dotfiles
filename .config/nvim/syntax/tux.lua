-- .tux files: see lua/tux.lua.
if vim.b.current_syntax then return end
require('tux').attach(vim.api.nvim_get_current_buf())
vim.b.current_syntax = 'tux'
