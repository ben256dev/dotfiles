-- Options
vim.opt.termguicolors = true
vim.opt.relativenumber = true
vim.opt.number = true
vim.opt.tabstop = 4
vim.opt.shiftwidth = 4
vim.opt.expandtab = true
vim.opt.ttimeoutlen = 0
vim.opt.showmode = false

-- The clipboard through xclip, as Neovim would (on X11), but with xclip's
-- output to /dev/null. xclip stays to hand the copy out, and says "Waiting
-- for selection request number N" on stderr after each paste; Neovim keeps
-- that stderr, so once Neovim quits, the message after the first paste
-- kills xclip (a pipe with no reader), and the clipboard is gone.
if vim.env.DISPLAY and vim.fn.executable('xclip') == 1 then
  local function copy(selection)
    return { 'sh', '-c', 'exec xclip -quiet -i -selection ' .. selection .. ' >/dev/null 2>&1' }
  end
  vim.g.clipboard = {
    name = 'xclip (quiet)',
    copy = { ['+'] = copy('clipboard'), ['*'] = copy('primary') },
    paste = {
      ['+'] = { 'xclip', '-o', '-selection', 'clipboard' },
      ['*'] = { 'xclip', '-o', '-selection', 'primary' },
    },
    cache_enabled = 1,
  }
end

vim.g.mapleader = ' '
vim.g.python_highlight_all = 1
vim.g.markdown_fenced_languages = {
  'bash=sh', 'sh', 'python', 'c', 'cpp', 'json', 'html', 'javascript', 'typescript',
}

-- Pure black instead of onedark's grey (dark mode, non-transparent only).
local black_background = {
  Normal = { bg = '#000000' },
  NonText = { bg = '#000000' },
  EndOfBuffer = { bg = '#000000' },
  SignColumn = { bg = '#000000' },
}

-- The editor's background right now: '#rrggbb', or 'NONE' when transparent.
local function editor_bg()
  local bg = vim.api.nvim_get_hl(0, { name = 'Normal', link = false }).bg
  return bg and string.format('#%06x', bg) or 'NONE'
end

-- Tell tmux this pane's background, so its unfocused status bar matches the
-- editor (.tmux/focus.sh reads @editor_bg); clear it when Neovim exits.
if vim.env.TMUX and vim.env.TMUX_PANE then
  local function tell_tmux(bg)
    local args = bg and { 'tmux', 'set', '-p', '-t', vim.env.TMUX_PANE, '@editor_bg', bg == 'NONE' and 'default' or bg }
      or { 'tmux', 'set', '-pu', '-t', vim.env.TMUX_PANE, '@editor_bg' }
    pcall(vim.system, args)
  end
  local group = vim.api.nvim_create_augroup('tmux_editor_bg', { clear = true })
  vim.api.nvim_create_autocmd({ 'VimEnter', 'ColorScheme', 'VimResume' }, {
    group = group,
    callback = function() tell_tmux(editor_bg()) end,
  })
  vim.api.nvim_create_autocmd({ 'VimLeavePre', 'VimSuspend' }, {
    group = group,
    callback = function()
      -- Synchronous: Neovim may be gone before an async job runs.
      pcall(function()
        vim.system({ 'tmux', 'set', '-pu', '-t', vim.env.TMUX_PANE, '@editor_bg' }):wait()
      end)
    end,
  })
end

-- Neovim reads every .asm file as GNU as (AT&T) unless the file says
-- otherwise, so fasm's `format ELF64` or NASM's `section .text` come out
-- wrong. Look at the first lines: fasm starts with a `format` directive, and
-- NASM has `bits`, `section .x` or `global` with no leading dot (GNU's
-- directives all start with one). Anything else gets Neovim's own guess.
vim.filetype.add({
  extension = {
    -- Terminal UX messages, as dgett's messages.tux (syntax/tux.lua).
    tux = 'tux',
    asm = function(path, bufnr)
      for _, line in ipairs(vim.api.nvim_buf_get_lines(bufnr, 0, 50, false)) do
        line = line:lower()
        if line:match('^%s*format%s+%a') then
          return 'fasm'
        elseif line:match('^%s*%[?bits%s+%d') or line:match('^%s*section%s+%.')
          or line:match('^%s*global%s+[%a_]') then
          return 'nasm'
        end
      end
      return require('vim.filetype.detect').asm(path, bufnr)
    end,
  },
})

-- Bootstrap lazy.nvim
local lazypath = vim.fn.stdpath('data') .. '/lazy/lazy.nvim'
if not vim.uv.fs_stat(lazypath) then
  vim.fn.system({
    'git', 'clone', '--filter=blob:none',
    'https://github.com/folke/lazy.nvim.git',
    '--branch=stable', lazypath,
  })
end
vim.opt.rtp:prepend(lazypath)

-- Plugins
require('lazy').setup({

  -- Colorscheme
  {
    'navarasu/onedark.nvim',
    lazy = false,
    priority = 1000,
    config = function()
      require('onedark').setup({
        style = 'dark',
        transparent = false,
        term_colors = true,
        ending_tildes = false,
        code_style = {
          comments = 'italic',
        },
        highlights = black_background,
      })
      require('onedark').load()
    end,
  },

  -- C3 syntax highlighting (the upstream runtime lives under vim/).
  {
    'c3lang/editor-plugins',
    lazy = false,
    config = function(plugin)
      vim.opt.rtp:append(plugin.dir .. '/vim')
      vim.filetype.add({
        extension = { c3 = 'c3', c3i = 'c3', c3t = 'c3' },
      })
    end,
  },

  -- LSP + Completion
  {
    'neovim/nvim-lspconfig',
    dependencies = {
      'hrsh7th/nvim-cmp',
      'hrsh7th/cmp-nvim-lsp',
      'hrsh7th/cmp-buffer',
      'hrsh7th/cmp-path',
      'L3MON4D3/LuaSnip',
      'saadparwaiz1/cmp_luasnip',
    },
    config = function()
      -- Every server gets nvim-cmp's completion capabilities.
      vim.lsp.config('*', { capabilities = require('cmp_nvim_lsp').default_capabilities() })

      -- c3lsp crashes on a file with no project root (a loose .c3 file), so
      -- only start it inside a C3 project or git repo.
      vim.lsp.config('c3', {
        cmd = { 'c3lsp' },
        filetypes = { 'c3' },
        root_dir = function(bufnr, on_dir)
          local root = vim.fs.root(bufnr, { 'project.json', 'manifest.json', '.git' })
          if root then
            on_dir(root)
          end
        end,
      })

      -- Godot's language server is a TCP port that only exists while the Godot
      -- editor is open. Check the port first, so a closed editor means no LSP
      -- instead of a connection error. If you open Godot after the file, :e it.
      local godot_port = tonumber(os.getenv('GDScript_Port') or '6005')
      vim.lsp.config('gdscript', {
        root_dir = function(bufnr, on_dir)
          local root = vim.fs.root(bufnr, { 'project.godot', '.git' })
          local probe = vim.uv.new_tcp()
          probe:connect('127.0.0.1', godot_port, function(err)
            probe:close()
            if not err then
              on_dir(root)
            end
          end)
        end,
      })

      -- Enable each server only when its binary is installed.
      local servers = {
        clangd = 'clangd',
        pyright = 'pyright-langserver',
        gopls = 'gopls',
        ts_ls = 'typescript-language-server',
        c3 = 'c3lsp',
      }
      for server, executable in pairs(servers) do
        if vim.fn.executable(executable) == 1 then
          vim.lsp.enable(server)
        end
      end
      vim.lsp.enable('gdscript')

      local cmp = require('cmp')
      local luasnip = require('luasnip')
      cmp.setup({
        snippet = {
          expand = function(args)
            luasnip.lsp_expand(args.body)
          end,
        },
        mapping = cmp.mapping.preset.insert({
          ['<C-b>'] = cmp.mapping.scroll_docs(-4),
          ['<C-f>'] = cmp.mapping.scroll_docs(4),
          ['<C-Space>'] = cmp.mapping.complete(),
          ['<C-e>'] = cmp.mapping.abort(),
        }),
        sources = cmp.config.sources({
          { name = 'nvim_lsp' },
          { name = 'luasnip' },
        }, {
          { name = 'buffer' },
          { name = 'path' },
        }),
      })
    end,
  },

  -- Formatting
  {
    'stevearc/conform.nvim',
    opts = {
      formatters_by_ft = {
        gdscript = { 'gdformat' },
      },
      format_after_save = {
        timeout_ms = 2000,
        lsp_format = 'never',
      },
    },
  },

  -- Statusline
  {
    'nvim-lualine/lualine.nvim',
    dependencies = { 'nvim-tree/nvim-web-devicons' },
    config = function()
      local lualine = require('lualine')
      local function statusline(focused)
        -- Unfocused (the terminal lost focus, like the tmux bar): same
        -- sections in the same places, but blue-grey text on the editor's
        -- own background (black, light, or none with Space tt).
        local theme = 'onedark'
        if not focused then
          local bg = editor_bg()
          local quiet = {
            a = { fg = '#aab2bf', bg = bg, gui = 'bold' },
            b = { fg = '#aab2bf', bg = bg },
            c = { fg = '#aab2bf', bg = bg },
          }
          theme = {}
          for _, mode in ipairs({ 'normal', 'insert', 'visual', 'replace', 'command', 'terminal', 'inactive' }) do
            theme[mode] = quiet
          end
        end
        return {
          options = {
            theme = theme,
            section_separators = '',
            component_separators = '',
          },
          sections = {
            lualine_a = { 'mode' },
            lualine_b = {
              'branch',
              { 'diff', colored = focused },
              { 'diagnostics', colored = focused },
            },
            lualine_c = { 'filename' },
            lualine_x = { function() return '󰌌 Space + ?' end },
            lualine_y = {},
            lualine_z = { 'progress', 'location' },
          },
          tabline = {
            lualine_a = { 'buffers' },
            lualine_z = { 'tabs' },
          },
        }
      end
      -- Where lualine has no background, Neovim shows the bars' base colours
      -- (One Dark's grey-blue), so give those the editor's background too
      -- while unfocused, and put them back afterwards.
      local bar_groups = { 'StatusLine', 'StatusLineNC', 'TabLine', 'TabLineFill', 'TabLineSel' }
      local saved_bars
      local function quiet_bars(focused)
        if focused then
          for name, hl in pairs(saved_bars or {}) do vim.api.nvim_set_hl(0, name, hl) end
          saved_bars = nil
        elseif not saved_bars then
          saved_bars = {}
          local bg = editor_bg()
          for _, name in ipairs(bar_groups) do
            local hl = vim.api.nvim_get_hl(0, { name = name, link = false })
            saved_bars[name] = hl
            vim.api.nvim_set_hl(0, name, vim.tbl_extend('force', hl, { bg = bg }))
          end
        end
      end
      lualine.setup(statusline(true))
      vim.api.nvim_create_autocmd({ 'FocusLost', 'FocusGained' }, {
        group = vim.api.nvim_create_augroup('lualine_focus', { clear = true }),
        callback = function(args)
          local focused = args.event == 'FocusGained'
          quiet_bars(focused)
          lualine.setup(statusline(focused))
        end,
      })
      -- A new colour scheme brings its own bar colours; forget the saved ones.
      vim.api.nvim_create_autocmd('ColorScheme', {
        group = 'lualine_focus',
        callback = function() saved_bars = nil end,
      })
    end,
  },

  -- Color preview
  {
    'NvChad/nvim-colorizer.lua',
    config = function()
      require('colorizer').setup({
        user_default_options = {
          mode = 'background',
        },
      })
    end,
  },

  -- HLSL syntax highlighting and indent. Its ftdetect misses .hlsli headers.
  {
    'beyondmarc/hlsl.vim',
    lazy = false,
    config = function()
      vim.filetype.add({
        extension = { hlsl = 'hlsl', hlsli = 'hlsl', fx = 'hlsl', fxh = 'hlsl' },
      })
    end,
  },

  -- Misc plugins
  { 'junegunn/vim-easy-align' },
  { 'tpope/vim-fugitive' },
  { 'junegunn/fzf', build = ':call fzf#install()' },
  { 'junegunn/fzf.vim' },
  { 'tpope/vim-repeat' },
}, {
  performance = {
    rtp = {
      -- Debian ships Neovim's bundled treesitter parsers (markdown, lua, vim,
      -- ...) in /usr/lib/nvim. Lazy's runtimepath reset drops it otherwise.
      paths = { '/usr/lib/nvim' },
    },
  },
})

-- nvim-lspconfig defers to Neovim's built-in :lsp command on 0.12+, which
-- means its usual :LspInfo alias is not created.
if vim.fn.exists(':LspInfo') == 0 then
  vim.api.nvim_create_user_command('LspInfo', 'checkhealth vim.lsp', {
    desc = 'Show LSP configuration and client status',
  })
end

-- Keybindings: Skeletons
local skeletons = vim.fn.stdpath('config') .. '/skeletons'
vim.keymap.set('n', ',c',     ':-1read ' .. skeletons .. '/skeleton.c<CR>4j$')
vim.keymap.set('n', ',sh',    ':-1read ' .. skeletons .. '/skeleton.sh<CR>:w<CR>:e<CR>2j')
vim.keymap.set('n', ',html',  ':-1read ' .. skeletons .. '/skeleton.html<CR>4jf>l')
vim.keymap.set('n', ',mainc', ':-1read ' .. skeletons .. '/skeleton.mainc<CR>')
vim.keymap.set('n', ',go',    ':-1read ' .. skeletons .. '/skeleton.go<CR>4j$')
vim.keymap.set('n', ',py',    ':-1read ' .. skeletons .. '/skeleton.py<CR>:w<CR>:e<CR>2j')
vim.keymap.set('n', ',c3',    ':-1read ' .. skeletons .. '/skeleton.c3<CR>4j$')

-- Keybindings: Brace/tag helpers
vim.keymap.set('i', ',fi', '{<CR>}<Esc>O')
vim.keymap.set('i', ',if', '{<CR>}<Esc>O')
vim.keymap.set('i', '><', '<ESC>a><ESC>bi<<ESC>yf>a/<ESC>hP')

-- Keybindings: FZF
vim.keymap.set('n', '<Leader>b',  ':Buffers<CR>')
vim.keymap.set('n', '<Leader>f',  ':Files<CR>')
vim.keymap.set('n', '<Leader>g',  ':GFiles<CR>')
vim.keymap.set('n', '<Leader>h:', ':History:<CR>')
vim.keymap.set('n', '<Leader>h/', ':History/<CR>')
vim.keymap.set('n', '<Leader>H:', 'q:')
vim.keymap.set('n', '<Leader>H/', 'q/')

-- Keybindings: Window navigation. Ctrl-w then m/n/e/i, the same direction keys
-- as tmux panes (prefix m/n/e/i) and bspwm windows (super + m/n/e/i).
-- This replaces Vim's rarely used Ctrl-w n (new window) and Ctrl-w i (split to
-- definition); Ctrl-w h/j/k/l still work.
vim.keymap.set('n', '<C-w>m', '<C-w>h', { desc = 'Window left' })
vim.keymap.set('n', '<C-w>n', '<C-w>j', { desc = 'Window down' })
vim.keymap.set('n', '<C-w>e', '<C-w>k', { desc = 'Window up' })
vim.keymap.set('n', '<C-w>i', '<C-w>l', { desc = 'Window right' })
-- The same without Ctrl-w: Ctrl-m/n/e/i, like Alt-m/n/e/i for tmux panes.
-- In normal mode these replace Ctrl-m and Ctrl-n (line down, like j),
-- Ctrl-e (scroll a line) and Ctrl-i (jump forward; Ctrl-o still jumps
-- back). Ctrl-m and Ctrl-i are only told apart from Enter and Tab through
-- extended keys (tmux's extended-keys, in .tmux.conf). Even then, a key
-- with no mapping of its own falls back to its Ctrl twin's, so Enter gets
-- one that keeps Vim's Enter (Tab already has its own, below).
vim.keymap.set('n', '<CR>', '<CR>', { desc = 'Line down (keeps Enter off Ctrl-m)' })
vim.keymap.set('n', '<C-m>', '<C-w>h', { desc = 'Window left' })
vim.keymap.set('n', '<C-n>', '<C-w>j', { desc = 'Window down' })
vim.keymap.set('n', '<C-e>', '<C-w>k', { desc = 'Window up' })
vim.keymap.set('n', '<C-i>', '<C-w>l', { desc = 'Window right' })
-- Ctrl-e's scroll a line down moves to Ctrl-k, unused in normal mode, as
-- the down to Ctrl-y's up. (Insert mode's Ctrl-k digraphs are untouched.)
vim.keymap.set({ 'n', 'x' }, '<C-k>', '<C-e>', { desc = 'Scroll down a line' })

-- Keybindings: Browser-style buffer navigation
vim.keymap.set({ 'n', 'i', 'x' }, '<C-Tab>', '<Cmd>bnext<CR>', {
  desc = 'Move to the next buffer',
})
vim.keymap.set({ 'n', 'i', 'x' }, '<C-S-Tab>', '<Cmd>bprevious<CR>', {
  desc = 'Move to the previous buffer',
})
-- Legacy terminals may report Ctrl-Tab as Tab and Ctrl-Shift-Tab as Shift-Tab.
-- Those terminals also send Ctrl-I as Tab, so there Ctrl-I (jump forward)
-- switches buffers instead.
vim.keymap.set('n', '<Tab>', '<Cmd>bnext<CR>', {
  desc = 'Move to the next buffer',
})
vim.keymap.set('n', '<S-Tab>', '<Cmd>bprevious<CR>', {
  desc = 'Move to the previous buffer',
})

-- Keybindings: Cheatsheet
vim.keymap.set('n', '<leader>?', function()
  local cheatsheet = vim.fn.stdpath('config') .. '/CHEATSHEET.md'
  vim.cmd('split ' .. vim.fn.fnameescape(cheatsheet))
  vim.bo.bufhidden = 'wipe'
end, { desc = 'Open Neovim cheatsheet' })

-- Keybindings: EasyAlign
vim.keymap.set('x', 'ga', '<Plug>(EasyAlign)')
vim.keymap.set('n', 'ga', '<Plug>(EasyAlign)')

-- Color toggles: transparent background, light/dark
vim.g.transparent_bg = false
vim.g.light_mode = false

local function apply_color_mode()
  local onedark = require('onedark')
  local style = vim.g.light_mode and 'light' or 'dark'

  onedark.set_options('style', style)
  onedark.set_options('transparent', vim.g.transparent_bg)
  onedark.set_options(
    'highlights',
    not vim.g.light_mode and not vim.g.transparent_bg and black_background or {}
  )
  vim.opt.background = vim.g.light_mode and 'light' or 'dark'
  onedark.load()
end

local function toggle_transparent_bg()
  vim.g.transparent_bg = not vim.g.transparent_bg
  apply_color_mode()
end

local function toggle_light_mode()
  vim.g.light_mode = not vim.g.light_mode
  apply_color_mode()
end

vim.keymap.set('n', '<leader>tt', toggle_transparent_bg, { desc = 'Toggle transparent background' })
vim.keymap.set('n', '<leader>ll', toggle_light_mode, { desc = 'Toggle light / dark colors' })

-- Space y copies the selection to the system clipboard, just what's
-- selected (:y+ copies whole lines).
vim.keymap.set('x', '<leader>y', '"+y', { desc = 'Copy the selection to the clipboard' })

-- Autocommands (grouped so re-sourcing this file doesn't duplicate them).
-- Go and GDScript tab settings come from Neovim's own ftplugins.
local augroup = vim.api.nvim_create_augroup('user_config', { clear = true })

-- The C3 plugin ships no indent file, so Enter after a { didn't indent.
-- C3's braces are C's, so Vim's C indenter does the job.
vim.api.nvim_create_autocmd('FileType', {
  group = augroup,
  pattern = { 'c3' },
  callback = function()
    vim.opt_local.cindent = true
  end,
})

vim.api.nvim_create_autocmd('FileType', {
  group = augroup,
  pattern = { 'html', 'text' },
  callback = function()
    vim.opt_local.wrap = false
  end,
})

-- Markdown checkboxes: "- [ ]" <-> "- [x]", on -, * and + bullets and numbered
-- items at any indent. Only the mark changes, so the cursor stays put.
local checkbox_patterns = {
  '^(%s*[%*%+%-]%s+%[)([ xX])%]',
  '^(%s*%d+[%.%)]%s+%[)([ xX])%]',
}

local function find_checkbox(line)
  for _, pattern in ipairs(checkbox_patterns) do
    local prefix, mark = line:match(pattern)
    if prefix then
      return prefix, mark
    end
  end
end

-- Check every checkbox on lines first..last, or uncheck them all if they're
-- all checked already. Lines without a checkbox are left alone.
local function toggle_checkboxes(first, last)
  local boxes, all_checked = {}, true
  for i, line in ipairs(vim.api.nvim_buf_get_lines(0, first - 1, last, false)) do
    local prefix, mark = find_checkbox(line)
    if prefix then
      table.insert(boxes, { row = first + i - 2, col = #prefix })
      all_checked = all_checked and mark ~= ' '
    end
  end
  local new_mark = all_checked and ' ' or 'x'
  local cursor = vim.api.nvim_win_get_cursor(0)
  for _, box in ipairs(boxes) do
    vim.api.nvim_buf_set_text(0, box.row, box.col, box.row, box.col + 1, { new_mark })
  end
  vim.api.nvim_win_set_cursor(0, cursor)
end

local function toggle_checkbox_line()
  local lnum = vim.fn.line('.')
  toggle_checkboxes(lnum, lnum)
end

local function toggle_checkbox_selection()
  local first, last = vim.fn.line('v'), vim.fn.line('.')
  if first > last then
    first, last = last, first
  end
  toggle_checkboxes(first, last)
  vim.api.nvim_feedkeys(vim.keycode('<Esc>'), 'nx', false)
end

vim.api.nvim_create_autocmd('FileType', {
  group = augroup,
  pattern = { 'markdown' },
  callback = function()
    vim.opt_local.wrap = true
    vim.opt_local.breakindent = true
    vim.keymap.set('n', '<leader>x', toggle_checkbox_line, { buffer = true, desc = 'Toggle Markdown checkbox' })
    vim.keymap.set('x', '<leader>x', toggle_checkbox_selection, { buffer = true, desc = 'Toggle Markdown checkboxes in selection' })
  end,
})

pcall(dofile, vim.fn.expand('~/ben256/editor/nvim/ben256.lua'))
