-- .tux (terminal UX): a program's user-facing messages, as in dgett's
-- messages.tux. Each [key] header starts a message; <red>...</red> and the
-- like colour text; "$ cmd # comment" is a suggested command and a lone "$"
-- a blank line among them. Text before the first header is notes.
--
-- The tags and the "$ " markers are concealed (ftplugin/tux.lua sets
-- conceallevel), so a message reads as the terminal shows it; the line under
-- the cursor shows them again, for editing.
if vim.b.current_syntax then return end

vim.cmd([[
syntax sync fromstart
syntax match tuxNotes /\%^\_.\{-}\ze\n\[[a-z0-9._-]\+\]$/
syntax match tuxHeader /^\[[a-z0-9._-]\+\]$/
syntax match tuxHint /^\$ .*$/ contains=tuxHintMark
syntax match tuxHintMark /^\$ / contained conceal
syntax match tuxHintMark /^\$$/ conceal
]])
for _, name in ipairs({ 'red', 'cyan', 'orange', 'gray', 'yellow', 'hint' }) do
  vim.cmd(string.format(
    [[syntax region tux_%s matchgroup=tuxTag start=/<%s>/ end=/<\/%s>/ concealends oneline keepend]],
    name, name, name))
end

-- The colours dgett prints (messages.go), in the terminal's palette: Ghostty's
-- if it's here, as v ! does, otherwise the colour scheme's.
local function palette()
  if vim.g.tux_palette then return vim.g.tux_palette end
  local colors = {}
  if vim.fn.executable('ghostty') == 1 then
    for _, args in ipairs({ { 'ghostty', '+show-config' }, { 'ghostty', '+show-config', '--default' } }) do
      for line in vim.fn.system(args):gmatch('[^\n]+') do
        local n, hex = line:match('^palette = (%d+)=(#%x+)$')
        if n and not colors[n] then colors[n] = hex end
      end
    end
  end
  vim.g.tux_palette = colors
  return colors
end

local function define()
  local colors = palette()
  local function c(n) return colors[tostring(n)] or vim.g['terminal_color_' .. n] end
  local groups = {
    tux_red = { fg = c(1), bold = true },
    tux_cyan = { fg = c(6), bold = true },
    tux_orange = { fg = '#ff8700', bold = true },
    tux_gray = { fg = c(8) },
    tux_yellow = { fg = c(3), bold = true },
    tux_hint = { fg = c(4), bold = true },
  }
  groups.tuxHint = groups.tux_hint
  for name, definition in pairs(groups) do
    vim.api.nvim_set_hl(0, name, definition)
  end
  vim.api.nvim_set_hl(0, 'tuxHeader', { link = 'Title' })
  vim.api.nvim_set_hl(0, 'tuxNotes', { link = 'Comment' })
  vim.api.nvim_set_hl(0, 'tuxTag', { link = 'Comment' })
  vim.api.nvim_set_hl(0, 'tuxHintMark', { link = 'Comment' })
end
define()
vim.api.nvim_create_autocmd('ColorScheme', {
  group = vim.api.nvim_create_augroup('tux_syntax', { clear = true }),
  callback = define,
})

vim.b.current_syntax = 'tux'
