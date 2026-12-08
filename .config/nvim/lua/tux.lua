-- .tux (terminal UX): a program's user-facing messages and their colours,
-- as in dgett's dgett.tux. Before the first [key] header are notes and the
-- lets, "let name = style  # note", where style is any of bold, italic,
-- underline, a 256-colour number or #rrggbb. After it, each [key] starts a
-- message; <name>...</name> colours text with a let, "$ cmd # comment" is a
-- suggested command (in the hint let's colour) and a lone "$" a blank line
-- among them.
--
-- The tags and the "$ " markers are concealed (ftplugin/tux.lua sets
-- conceallevel), so a message reads as the terminal shows it; the line under
-- the cursor shows them again, for editing. Each let's name is coloured as
-- it says. The lets are read again as you edit.
local M = {}

-- The 16 basic colours: Ghostty's, as v ! uses, otherwise the colour
-- scheme's (g:terminal_color_N), otherwise xterm's.
local xterm16 = { [0] = '#000000', '#cd0000', '#00cd00', '#cdcd00', '#0000ee', '#cd00cd', '#00cdcd', '#e5e5e5',
  '#7f7f7f', '#ff0000', '#00ff00', '#ffff00', '#5c5cff', '#ff00ff', '#00ffff', '#ffffff' }
local ghostty
local function color(n)
  if n < 16 then
    if not ghostty then
      ghostty = {}
      if vim.fn.executable('ghostty') == 1 then
        for _, args in ipairs({ { 'ghostty', '+show-config' }, { 'ghostty', '+show-config', '--default' } }) do
          for line in vim.fn.system(args):gmatch('[^\n]+') do
            local i, hex = line:match('^palette = (%d+)=(#%x+)$')
            if i and not ghostty[tonumber(i)] then ghostty[tonumber(i)] = hex end
          end
        end
      end
    end
    return ghostty[n] or vim.g['terminal_color_' .. n] or xterm16[n]
  elseif n < 232 then -- the 6x6x6 cube
    local steps = { 0, 95, 135, 175, 215, 255 }
    n = n - 16
    return string.format('#%02x%02x%02x', steps[math.floor(n / 36) + 1], steps[math.floor(n / 6) % 6 + 1], steps[n % 6 + 1])
  end
  local grey = 8 + (n - 232) * 10
  return string.format('#%02x%02x%02x', grey, grey, grey)
end

local function highlight(style)
  local hl = {}
  for word in style:gmatch('%S+') do
    local n = tonumber(word)
    if word == 'bold' or word == 'italic' or word == 'underline' then
      hl[word] = true
    elseif word:match('^#%x%x%x%x%x%x$') then
      hl.fg = word
    elseif n and n >= 0 and n <= 255 and n == math.floor(n) then
      hl.fg = color(n)
    end
  end
  return hl
end

local function group(name)
  return 'tux_' .. name:gsub('[^%w]', '_')
end

-- The lets: name and style, in order.
local function lets(buf)
  local out = {}
  for _, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    if line:match('^%[[a-z0-9._-]+%]$') then break end
    local name, style = line:match('^let ([a-z][a-z0-9._-]*) *= *(.-)%s*$')
    if name then
      table.insert(out, { name, (style:gsub('%s+#%s.*$', '')) })
    end
  end
  return out
end

-- Highlight groups for every tux buffer's lets, and the fixed ones.
function M.define()
  for _, buf in ipairs(vim.api.nvim_list_bufs()) do
    for _, let in ipairs(vim.b[buf].tux_lets or {}) do
      vim.api.nvim_set_hl(0, group(let[1]), highlight(let[2]))
    end
  end
  vim.api.nvim_set_hl(0, 'tuxHeader', { link = 'Title' })
  vim.api.nvim_set_hl(0, 'tuxNotes', { link = 'Comment' })
  vim.api.nvim_set_hl(0, 'tuxLet', { link = 'Comment' })
  vim.api.nvim_set_hl(0, 'tuxTag', { link = 'Comment' })
  vim.api.nvim_set_hl(0, 'tuxHintMark', { link = 'Comment' })
  vim.api.nvim_set_hl(0, 'tuxHint', { link = 'tux_hint', default = true })
end

-- (Re)build buf's syntax from its lets.
-- Without force, only when the lets have changed.
function M.syntax(buf, force)
  local current = lets(buf)
  if not force and vim.deep_equal(current, vim.b[buf].tux_lets) then return end
  vim.b[buf].tux_lets = current
  vim.api.nvim_buf_call(buf, function()
    vim.cmd([[
      syntax clear
      syntax sync fromstart
      syntax match tuxNotes /\%^\_.\{-}\ze\n\[[a-z0-9._-]\+\]$/ contains=tuxLet
      syntax match tuxLet /^let .*$/ contained
      syntax match tuxHeader /^\[[a-z0-9._-]\+\]$/
      syntax match tuxHint /^\$ .*$/ contains=tuxHintMark
      syntax match tuxHintMark /^\$ / contained conceal
      syntax match tuxHintMark /^\$$/ conceal
    ]])
    for _, let in ipairs(current) do
      local name, pattern = group(let[1]), vim.fn.escape(let[1], '.')
      vim.cmd(string.format(
        [[syntax region %s matchgroup=tuxTag start=/<%s>/ end=/<\/%s>/ concealends oneline keepend]],
        name, pattern, pattern))
      vim.cmd(string.format([[syntax match %s /^let \zs%s\ze *=/ contained containedin=tuxLet]], name, pattern))
    end
  end)
  M.define()
end

function M.attach(buf)
  M.syntax(buf, true)
  if vim.b[buf].tux_attached then return end
  vim.b[buf].tux_attached = true
  vim.api.nvim_create_autocmd({ 'TextChanged', 'InsertLeave', 'BufWritePost' }, {
    buffer = buf,
    callback = function() M.syntax(buf) end,
  })
end

vim.api.nvim_create_autocmd('ColorScheme', {
  group = vim.api.nvim_create_augroup('tux', { clear = true }),
  callback = M.define,
})

return M
