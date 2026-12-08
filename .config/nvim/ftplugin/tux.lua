-- Hide the .tux markup (syntax/tux.lua) everywhere but the cursor line.
vim.opt_local.conceallevel = 2
vim.opt_local.concealcursor = ''
vim.b.undo_ftplugin = (vim.b.undo_ftplugin and vim.b.undo_ftplugin .. ' | ' or '')
  .. 'setlocal conceallevel< concealcursor<'
