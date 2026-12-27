-- always set leader first!lua
vim.keymap.set("n", "<Space>", "<Nop>", { silent = true })
vim.g.mapleader = " "

-------------------------------------------------------------------------------
--
-- preferences
--
-------------------------------------------------------------------------------
-- set default winborder to rounded
vim.opt.winborder = "rounded"

-- nvim's default guicursor asks for a steady cursor and resets to steady on
-- exit, overriding Ghostty's cursor-style-blink. Request blinking explicitly.
vim.opt.guicursor = table.concat({
  "n-v-c:block-blinkwait500-blinkoff500-blinkon500",
  "i-ci-ve:ver25-blinkwait500-blinkoff500-blinkon500",
  "r-cr:hor20-blinkwait500-blinkoff500-blinkon500",
  "o:hor50",
}, ",")

-- nvim emits the terminfo Se capability on exit; outside tmux that is a hard
-- \27[2 q (steady). Restore a blinking block for the shell prompt.
vim.api.nvim_create_autocmd("VimLeave", {
  callback = function()
    io.write("\27[1 q")
  end,
})

-- treesitter folds; only nvim's lua ftplugin sets foldexpr, so set it globally
vim.opt.foldmethod = "expr"
vim.opt.foldexpr = "v:lua.vim.treesitter.foldexpr()"
-- open files fully unfolded, then fold on demand with za
vim.opt.foldlevelstart = 99
-- very basic "continue indent" mode (autoindent) is always on in neovim
-- could try smartindent/cindent, but meh.
-- vim.opt.cindent = true
-- XXX
-- vim.opt.cmdheight = 2
-- vim.opt.completeopt = 'menuone,noinsert,noselect'
-- not setting updatedtime because I use K to manually trigger hover effects
-- and lowering it also changes how frequently files are written to swap.
-- vim.opt.updatetime = 300
-- if key combos seem to be "lagging"
-- http://stackoverflow.com/questions/2158516/delay-before-o-opens-a-new-line
-- vim.opt.timeoutlen = 300
-- keep more context on screen while scrolling
vim.opt.scrolloff = 2
-- enable wrap lines
vim.opt.wrap = true
-- always draw sign column. prevents buffer moving when adding/deleting sign
vim.opt.signcolumn = "yes"
-- sweet sweet relative line numbers
vim.opt.relativenumber = true
-- and show the absolute line number for the current line
vim.opt.number = true
-- keep current content top + left when splitting
vim.opt.splitright = true
vim.opt.splitbelow = true
-- infinite undo!
-- NOTE: ends up in ~/.local/state/nvim/undo/
vim.opt.undofile = true
--" Decent wildmenu
-- in completion, when there is more than one match,
-- list all matches, and only complete to longest common match
vim.opt.wildmode = "list:longest"
-- when opening a file with a command (like :e),
-- don't suggest files like there:
vim.opt.wildignore = ".hg,.svn,*~,*.png,*.jpg,*.gif,*.min.js,*.swp,*.o,vendor,dist,_site"
-- case-insensitive search/replace
vim.opt.ignorecase = true
-- unless uppercase in search term
vim.opt.smartcase = true
-- never ever make my terminal beep
vim.opt.vb = true
-- more useful diffs (nvim -d)
--- by ignoring whitespace
vim.opt.diffopt:append "iwhite"
--- and using a smarter algorithm
--- https://vimways.org/2018/the-power-of-diff/
--- https://stackoverflow.com/questions/32365271/whats-the-difference-between-git-diff-patience-and-git-diff-histogram
--- https://luppeng.wordpress.com/2020/10/10/when-to-use-each-of-the-git-diff-algorithms/
vim.opt.diffopt:append "algorithm:histogram"
vim.opt.diffopt:append "indent-heuristic"
--- except in Rust where the rule is 100 characters
vim.api.nvim_create_autocmd("FileType", { pattern = "rust", command = "set colorcolumn=100" })
-- show more hidden characters
-- also, show tabs nicer
vim.opt.list = true
vim.opt.listchars = "tab:^ ,nbsp:¬,extends:»,precedes:«,trail:•"

-- prevent override buffer to system clipboard
vim.opt.clipboard = ""

local function rex_clipboard()
  local pbcopy = { "env", "-u", "LC_ALL", "LC_CTYPE=UTF-8", "pbcopy" }
  local pbpaste = { "env", "-u", "LC_ALL", "LC_CTYPE=UTF-8", "pbpaste" }
  local osc52_copy = require("vim.ui.clipboard.osc52").copy("+")

  local function copy(lines)
    local host_lines = {}
    for i, line in ipairs(lines) do
      -- Send NUL as NUL, like Neovim's built-in pbcopy provider; a plain join makes it a line break.
      host_lines[i] = (line:gsub("\n", "\0"))
    end
    -- vim.system raises when the command cannot start; catch only that, not a Ctrl-C in wait().
    local started, proc = pcall(vim.system, pbcopy, { stdin = table.concat(host_lines, "\n") })
    if not started then
      vim.notify("clipboard: pbcopy failed: " .. tostring(proc), vim.log.levels.WARN)
    else
      local result = proc:wait(2000)
      if result.code ~= 0 or (result.signal or 0) ~= 0 then
        local msg = ("clipboard: pbcopy failed (code %d, signal %d): %s"):format(
          result.code or -1,
          result.signal or 0,
          vim.trim(result.stderr or "")
        )
        vim.notify(msg, vim.log.levels.WARN)
      end
    end
    -- Send OSC 52 last, like opencode: the Rex client is the clipboard the user sees.
    osc52_copy(lines)
  end

  return {
    name = "pbcopy+OSC 52",
    copy = { ["+"] = copy, ["*"] = copy },
    paste = { ["+"] = pbpaste, ["*"] = pbpaste },
  }
end

-- Over ssh/mosh, pbcopy/wl-copy would hit the remote host's clipboard, not ours.
-- In tmux, ask the session: panes opened before an ssh attach lack SSH_CONNECTION.
local over_ssh = vim.env.SSH_CONNECTION or vim.env.SSH_TTY
if vim.env.TMUX then
  over_ssh = vim.fn.system({ "tmux", "show-environment", "SSH_CONNECTION" }):match("^SSH_CONNECTION=")
end
-- Rex clients connect through the Rex server, not ssh, so a Rex terminal has no SSH_* variables.
-- FIXME: a tmux pane keeps the environment of its start. A pane opened before a Rex attach copies
-- only to pbcopy; a pane with REX_BLOCK keeps the OSC 52 copy after a local attach.
local in_rex = vim.env.TERM_PROGRAM == "rex" or vim.env.REX_BLOCK ~= nil
if over_ssh then
  vim.g.clipboard = "osc52"
elseif in_rex and vim.fn.executable("pbcopy") == 1 and vim.fn.executable("pbpaste") == 1 then
  vim.g.clipboard = rex_clipboard()
elseif in_rex then
  vim.g.clipboard = "osc52"
end

-- Use Ctrl+c to copy system clipboard
vim.keymap.set("v", "<C-c>", "\"+y", { desc = "Copy selected text to system clipboard" })

-- Allow clipboard copy paste in neovim
vim.g.neovide_input_use_logo = 1
vim.api.nvim_set_keymap('', '<D-v>', '+p<CR>', { noremap = true, silent = true })
vim.api.nvim_set_keymap('!', '<D-v>', '<C-R>+', { noremap = true, silent = true })
vim.api.nvim_set_keymap('t', '<D-v>', '<C-R>+', { noremap = true, silent = true })
vim.api.nvim_set_keymap('v', '<D-v>', '<C-R>+', { noremap = true, silent = true })

-- highlight cursorline
vim.opt.cursorline = true

-- Use two-space indentation by default and four spaces for Rust.
vim.opt.tabstop = 2
vim.opt.shiftwidth = 2
vim.opt.softtabstop = 2
vim.opt.expandtab = true

local rust_indent = vim.api.nvim_create_augroup("rust_indent", { clear = true })
vim.api.nvim_create_autocmd("FileType", {
  pattern = "rust",
  group = rust_indent,
  callback = function()
    vim.bo.tabstop = 4
    vim.bo.shiftwidth = 4
    vim.bo.softtabstop = 4
    vim.bo.expandtab = true
  end,
})

-- Shift left/right selected lines
vim.keymap.set("v", "<Tab>", ">gv", { desc = "Shift selected line(s) to the right" })
vim.keymap.set("v", "<S-Tab>", "<gv", { desc = "Shift selected line(s) to the left" })

-- Move lines up/down

vim.keymap.set("v", "<A-Down>", ":m'>+<CR>gv=gv", { desc = "Move line down" })
vim.keymap.set("v", "<A-Up>", ":m-2<CR>gv=gv", { desc = "Move line up" })
vim.keymap.set("i", "<A-Down>", "<Esc>:m+<CR>==gi", { desc = "Move line down" })
vim.keymap.set("i", "<A-Up>", "<Esc>:m-2<CR>==gi", { desc = "Move line up" })
vim.keymap.set("n", "<A-Down>", ":m+<CR>==", { desc = "Move line down" })
vim.keymap.set("n", "<A-Up>", ":m-2<CR>==", { desc = "Move line up" })


-- vnoremap <C-r> "hy:%s/<C-r>h//gc<left><left><left>
vim.keymap.set("v", "<C-r>", "\"hy:%s/<C-r>h//gc<left><left><left>", { desc = "Replace all selected text" })

-------------------------------------------------------------------------------
--
-- hotkeys
--
-------------------------------------------------------------------------------
-- search buffers
vim.keymap.set("n", "<leader>;", "<cmd>Buffers<cr>")
-- quick-save
vim.keymap.set("n", "<leader>w", "<cmd>w<cr>")
-- new empty buffers
vim.keymap.set("n", "<leader>bb", "<cmd>enew<cr>", { desc = "New buffer in current window" })
vim.keymap.set("n", "<leader>bn", "<cmd>new<cr>", { desc = "New buffer in horizontal split" })
vim.keymap.set("n", "<leader>bv", "<cmd>vnew<cr>", { desc = "New buffer in vertical split" })
-- make missing : less annoying
vim.keymap.set("n", ";", ":")

-- Ctrl+j and Ctrl+k as Esc
vim.keymap.set("n", "<C-j>", "<Esc>")
vim.keymap.set("i", "<C-j>", "<Esc>")
vim.keymap.set("v", "<C-j>", "<Esc>")
vim.keymap.set("s", "<C-j>", "<Esc>")
vim.keymap.set("x", "<C-j>", "<Esc>")
vim.keymap.set("c", "<C-j>", "<Esc>")
vim.keymap.set("o", "<C-j>", "<Esc>")
vim.keymap.set("l", "<C-j>", "<Esc>")
vim.keymap.set("t", "<C-j>", "<Esc>")
-- Ctrl-j is a little awkward unfortunately:
-- https://github.com/neovim/neovim/issues/5916
-- So we also map Ctrl+k
vim.keymap.set("n", "<C-k>", "<Esc>")
vim.keymap.set("i", "<C-k>", "<Esc>")
vim.keymap.set("v", "<C-k>", "<Esc>")
vim.keymap.set("s", "<C-k>", "<Esc>")
vim.keymap.set("x", "<C-k>", "<Esc>")
vim.keymap.set("c", "<C-k>", "<Esc>")
vim.keymap.set("o", "<C-k>", "<Esc>")
vim.keymap.set("l", "<C-k>", "<Esc>")
vim.keymap.set("t", "<C-k>", "<Esc>")
-- Esc to stop searching
vim.keymap.set("n", "<Esc>", "<cmd>nohlsearch<cr>")
-- Jump to start and end of line using the home row keys
vim.keymap.set("", "H", "^")
vim.keymap.set("", "L", "$")
-- Neat X clipboard integration
-- <leader>p will paste clipboard into buffer
-- <leader>c will copy entire buffer into clipboard
vim.keymap.set("n", "<leader>p", "<cmd>read !wl-paste<cr>")
vim.keymap.set("n", "<leader>c", "<cmd>w !wl-copy<cr><cr>")

-- <leader><leader> toggles between buffers
vim.keymap.set("n", "<leader><leader>", "<c-^>")
-- <C--> also toggles between buffers (like <C-^>)
-- Works with terminals supporting CSI u / Kitty keyboard protocol (Ghostty, Kitty, WezTerm)
vim.keymap.set("n", "<C-->", "<c-^>")
-- <leader>, shows/hides hidden characters
vim.keymap.set("n", "<leader>,", ":set invlist<cr>")
-- always center search results
vim.keymap.set("n", "n", "nzz", { silent = true })
vim.keymap.set("n", "N", "Nzz", { silent = true })
vim.keymap.set("n", "*", "*zz", { silent = true })
vim.keymap.set("n", "#", "#zz", { silent = true })
vim.keymap.set("n", "g*", "g*zz", { silent = true })
-- "very magic" (less escaping needed) regexes by default
vim.keymap.set("n", "?", "?\\v")
vim.keymap.set("n", "/", "/\\v")
vim.keymap.set("c", "%s/", "%sm/")
-- open new file adjacent to current file
vim.keymap.set("n", "<leader>o", ':e <C-R>=expand("%:p:h") . "/" <cr>')
-- let the left and right arrows be useful: they can switch buffers
vim.keymap.set("n", "<left>", ":bp<cr>")
vim.keymap.set("n", "<right>", ":bn<cr>")
-- make j and k move by visual line, not actual line, when text is soft-wrapped
vim.keymap.set("n", "j", "gj")
vim.keymap.set("n", "k", "gk")
-- handy keymap for replacing up to next _ (like in variable names)
vim.keymap.set("n", "<leader>m", "ct_")
-- F1 is pretty close to Esc, so you probably meant Esc
vim.keymap.set("", "<F1>", "<Esc>")
vim.keymap.set("i", "<F1>", "<Esc>")

vim.o.scrolloff = 8

-------------------------------------------------------------------------------
--
-- autocommands
--
-------------------------------------------------------------------------------
-- highlight yanked text
-- vim.api.nvim_create_autocmd("TextYankPost", {
--   pattern = "*",
--   command = "silent! lua vim.highlight.on_yank({ timeout = 100 })",
-- })

-- workaround for treesitter highlighting getting out of sync
-- https://github.com/nvim-treesitter/nvim-treesitter/issues/3363
vim.api.nvim_create_autocmd({ "BufEnter", "BufWritePost", "TextChanged", "InsertLeave" }, {
  pattern = "*",
  callback = function(ev)
    local buf = ev.buf
    if vim.bo[buf].filetype ~= "" and vim.treesitter.highlighter.active[buf] then
      vim.treesitter.stop(buf)
      vim.treesitter.start(buf)
    end
  end,
})

-- jump to last edit position on opening file
vim.api.nvim_create_autocmd("BufReadPost", {
  pattern = "*",
  callback = function()
    if vim.fn.line "'\"" > 1 and vim.fn.line "'\"" <= vim.fn.line "$" then
      -- except for in git commit messages
      -- https://stackoverflow.com/questions/31449496/vim-ignore-specifc-file-in-autocommand
      if not vim.fn.expand("%:p"):find(".git", 1, true) then
        vim.cmd 'exe "normal! g\'\\""'
      end
    end
  end,
})
-- prevent accidental writes to buffers that shouldn't be edited
vim.api.nvim_create_autocmd("BufRead", { pattern = "*.orig", command = "set readonly" })
vim.api.nvim_create_autocmd("BufRead", { pattern = "*.pacnew", command = "set readonly" })
-- leave paste mode when leaving insert mode (if it was on)
vim.api.nvim_create_autocmd("InsertLeave", { pattern = "*", command = "set nopaste" })
-- help filetype detection (add as needed)
--vim.api.nvim_create_autocmd('BufRead', { pattern = '*.ext', command = 'set filetype=someft' })
-- detect Helm chart files: templates/*.yaml|*.yml|*.tpl, Chart.yaml, and *.gotmpl
vim.filetype.add({
  extension = {
    gotmpl = "helm",
  },
  filename = {
    ["Chart.yaml"] = "helm",
    ["Chart.lock"] = "yaml",
  },
  pattern = {
    [".*/templates/.*%.ya?ml"] = "helm",
    [".*/templates/.*%.tpl"] = "helm",
    ["helmfile.*%.ya?ml"] = "helm",
  },
})
-- correctly classify mutt buffers
local email = vim.api.nvim_create_augroup("email", { clear = true })
vim.api.nvim_create_autocmd({ "BufNewFile", "BufRead" }, {
  pattern = "/tmp/mutt*",
  group = email,
  command = "setfiletype mail",
})
-- also, produce "flowed text" wrapping
-- https://brianbuccola.com/line-breaks-in-mutt-and-vim/
vim.api.nvim_create_autocmd("FileType", {
  pattern = "mail",
  group = email,
  command = "setlocal formatoptions+=w",
})
-- shorter columns in text because it reads better that way
local text = vim.api.nvim_create_augroup("text", { clear = true })
for _, pat in ipairs { "text", "markdown", "mail", "gitcommit" } do
  vim.api.nvim_create_autocmd("FileType", {
    pattern = pat,
    group = text,
    command = "setlocal spell tw=72 colorcolumn=73",
  })
end
--- tex has so much syntax that a little wider is ok
vim.api.nvim_create_autocmd("FileType", {
  pattern = "tex",
  group = text,
  command = "setlocal spell tw=80 colorcolumn=81",
})
vim.o.termguicolors = true
vim.o.background = "dark"

-- Remove colorcolumn from all files
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "*" },
  callback = function()
    vim.opt.colorcolumn = ""
  end,
})

local function find_git_root()
  local d = vim.fn.expand("%:p:h", nil, nil)
  for _ = 1, 10 do
    if vim.fn.isdirectory(d .. "/.git/") ~= 0 or vim.fn.filereadable(d .. "/.git") ~= 0 then
      return d
    end
    d = d .. "/.."
  end
  return nil
end

vim.api.nvim_create_user_command("CdGitRootDir", function()
  local root = find_git_root()
  if root then
    vim.api.nvim_set_current_dir(root)
  end
end, {})

-- alias CdGitRootDir to cdgd
vim.cmd([[cnoreabbrev <expr> cdgd ((getcmdtype() == ':' && getcmdline() == 'cdgd') ? 'CdGitRootDir' : 'cdgd')]])

vim.o.autochdir = false

vim.g.base46_cache = vim.fn.stdpath "data" .. "/base46_cache/"

-- No compiler means a bare remote box: skip parser builds, LSP installs and Copilot there.
local has_cc = vim.fn.executable("cc") == 1

-------------------------------------------------------------------------------
--
-- plugin configuration
--
-------------------------------------------------------------------------------
-- first, grab the manager
-- https://github.com/folke/lazy.nvim
local lazypath = vim.fn.stdpath "data" .. "/lazy/lazy.nvim"
if not vim.loop.fs_stat(lazypath) then
  vim.fn.system {
    "git",
    "clone",
    "--filter=blob:none",
    "https://github.com/folke/lazy.nvim.git",
    "--branch=stable", -- latest stable release
    lazypath,
  }
end
vim.opt.rtp:append("/usr/local/bin/fzf")
vim.opt.rtp:prepend(lazypath)
-- then, setup!
require("lazy").setup {
  "nvim-lua/plenary.nvim",
  { "nvim-tree/nvim-web-devicons", lazy = true },

  {
    "nvchad/ui",
    config = function()
      require "nvchad"
    end
  },
  {
    "nvchad/base46",
    lazy = true,
    build = function()
      require("base46").load_all_highlights()
    end,
  },
  {
    'windwp/nvim-autopairs',
    event = "InsertEnter",
    config = true
  },
  {
    "folke/noice.nvim",
    event = "VeryLazy",
    opts = {
      lsp = {
        -- override markdown rendering so that **cmp** and other plugins use **Treesitter**
        override = {
          ["vim.lsp.util.convert_input_to_markdown_lines"] = true,
          ["vim.lsp.util.stylize_markdown"] = true,
          ["cmp.entry.get_documentation"] = true,
        },
      },
      -- you can enable a preset for easier configuration
      presets = {
        bottom_search = true,         -- use a classic bottom cmdline for search
        command_palette = true,       -- position the cmdline and popupmenu together
        long_message_to_split = true, -- long messages will be sent to a split
        inc_rename = false,           -- enables an input dialog for inc-rename.nvim
        lsp_doc_border = true,        -- add a border to hover docs and signature help
      },

      routes = {
        {
          filter = { event = 'msg_show', kind = { 'shell_out', 'shell_err' } },
          view = 'split',
          opts = {
            level = 'info',
            skip = false,
            replace = false,
          },
        },
      },
    },
    dependencies = {
      "MunifTanjim/nui.nvim",
      "folke/snacks.nvim",
    }
  },
  {
    'akinsho/toggleterm.nvim',
    version = "*",
    opts = {
      open_mapping = [[<C-t>]],
      direction = 'horizontal',
      shade_terminals = true,
      size = function(term)
        if term.direction == "horizontal" then
          return 20
        elseif term.direction == "vertical" then
          return vim.o.columns * 0.4
        end
      end
    }
  },
  {
    'lewis6991/gitsigns.nvim',
    opts = {
      signs = {
        add = { text = '+' },
        change = { text = '~' },
        delete = { text = '_' },
        topdelete = { text = '‾' },
        changedelete = { text = '~' },
      },
    },
  },
  { 'sindrets/diffview.nvim' },
  { "f-person/git-blame.nvim" },
  {
    "obsidian-nvim/obsidian.nvim",
    cond = vim.fn.isdirectory(vim.fn.expand("~/vaults")) == 1, -- setup fails with no vault
    version = "*",
    opts = {
      legacy_commands = false,
      workspaces = {
        {
          name = "wiki",
          path = "~/vaults/wiki",
        },
        {
          name = "personal",
          path = "~/vaults/personal",
        },
      },
    },
  },
  {
    "nvim-treesitter/nvim-treesitter",
    build = ":TSUpdate",
    branch = "main",
    config = function()
      local parsers = {
        'bash',
        'c',
        'comment',
        'csv',
        'diff',
        'dockerfile',
        'gitignore',
        'go',
        'json',
        'lua',
        'luadoc',
        'make',
        'markdown',
        'markdown_inline',
        'nginx',
        'python',
        'query',
        'regex',
        'rust',
        'sql',
        'templ',
        'toml',
        'tsv',
        'typescript',
        'vim',
        'vimdoc',
        'xml',
        'yaml',
        'zig',
        'helm',
        'terraform',
        'hcl',
        'proto',
        'html',
        'latex',
        'typst'
      }

      if has_cc then
        require('nvim-treesitter').install(parsers)
      end

      vim.api.nvim_create_autocmd('FileType', {
        callback = function(args)
          local buf, filetype = args.buf, args.match

          local language = vim.treesitter.language.get_lang(filetype)
          if not language then
            return
          end

          -- check if parser exists and load it
          if not vim.treesitter.language.add(language) then
            return
          end

          -- enables syntax highlighting and other treesitter features
          vim.treesitter.start(buf, language)

          -- enables treesitter based indentation
          vim.bo.indentexpr = "v:lua.require'nvim-treesitter'.indentexpr()"
        end,
      })
    end
  },
  {
    "nvim-neotest/neotest",
    dependencies = {
      "nvim-neotest/nvim-nio",
      "nvim-lua/plenary.nvim",
      "antoinemadec/FixCursorHold.nvim",
      "nvim-treesitter/nvim-treesitter"
    }
  },
  {
    'akinsho/bufferline.nvim',
    version = "^4",
    dependencies = 'nvim-tree/nvim-web-devicons',
    config = function()
      require('bufferline').setup {}
    end
  },
  {
    'stevearc/oil.nvim',
    dependencies = {
      'nvim-lua/plenary.nvim',
      'nvim-tree/nvim-web-devicons',
      'MunifTanjim/nui.nvim',
    },
    config = function()
      require('oil').setup {
        keymaps = {
          ["g?"] = { "actions.show_help", mode = "n" },
          ["<CR>"] = "actions.select",
          ["<C-s>"] = { "actions.select", opts = { vertical = true } },
          ["<C-h>"] = { "actions.select", opts = { horizontal = true } },
          ["<C-t>"] = { "actions.select", opts = { tab = true } },
          ["gp"] = "actions.preview",
          ["<C-c>"] = { "actions.close", mode = "n" },
          ["<C-l>"] = "actions.refresh",
          ["-"] = { "actions.parent", mode = "n" },
          ["_"] = { "actions.open_cwd", mode = "n" },
          ["`"] = { "actions.cd", mode = "n" },
          ["g~"] = { "actions.cd", opts = { scope = "tab" }, mode = "n" },
          ["gs"] = { "actions.change_sort", mode = "n" },
          ["gx"] = "actions.open_external",
          ["g."] = { "actions.toggle_hidden", mode = "n" },
          ["g\\"] = { "actions.toggle_trash", mode = "n" },
        },
        use_default_keymaps = false,
        view_options = {
          show_hidden = true,
        },
        win_options = {
          signcolumn = "yes:2",
        },
      }

      -- Binding oil
      vim.keymap.set("n", "-", "<CMD>Oil<CR>", { desc = "Open parent directory" })
    end
  },
  {
    "refractalize/oil-git-status.nvim",
    config = true,
  },
  {
    'nvim-neo-tree/neo-tree.nvim',
    version = '^3',
    dependencies = {
      'nvim-lua/plenary.nvim',
      'nvim-tree/nvim-web-devicons',
      'MunifTanjim/nui.nvim',
    },
    lazy = false,
    keys = {
      { '<C-\\>', ':Neotree reveal<CR>', desc = 'NeoTree reveal', silent = true },
    },
    opts = {
      hide_root_node = true,
      retain_hidden_root_indent = true,
      filesystem = {
        filtered_items = {
          visible = true,
          hide_dotfiles = false,
          never_show = { ".DS_Store" },
        },
        window = {
          mappings = {
            ['<C-\\>'] = 'close_window',
            ['c'] = {
              'copy', config = { show_path = 'relative' }
            }
          },
        },
      },
      default_component_configs = {
        indent = {
          with_expanders = true,
          expander_collapsed = '',
          expander_expanded = '',
        },
      },
      window = {
        mappings = {
          ['Y'] = function(state)
            local node = state.tree:get_node()
            local filepath = node:get_id()
            local filename = node.name
            local modify = vim.fn.fnamemodify

            local results = {
              filepath,
              modify(filepath, ':.'),
              modify(filepath, ':~'),
              filename,
              modify(filename, ':r'),
              modify(filename, ':e'),
            }

            vim.ui.select({
              '1. Absolute path: ' .. results[1],
              '2. Path relative to CWD: ' .. results[2],
              '3. Path relative to HOME: ' .. results[3],
              '4. Filename: ' .. results[4],
              '5. Filename without extension: ' .. results[5],
              '6. Extension of the filename: ' .. results[6],
            }, { prompt = 'Choose to copy to clipboard:' }, function(choice)
              if not choice then return end
              local i = tonumber(choice:sub(1, 1))
              local result = results[i]
              vim.fn.setreg('+', result)
              vim.notify('Copied: ' .. result)
            end)
          end
        }
      }
    },
    config = function(_, opts)
      require('neo-tree').setup(opts)
      local events = require("neo-tree.events")
      events.fire_event(events.GIT_EVENT)
    end,
  },
  {
    'nvim-telescope/telescope.nvim', version = '*',
    dependencies = {
      'nvim-lua/plenary.nvim',
      {
        'nvim-telescope/telescope-fzf-native.nvim',
        build = 'make',
        cond = function()
          return has_cc and vim.fn.executable 'make' == 1
        end,
      },
      { 'nvim-telescope/telescope-ui-select.nvim' },
      {
        'nvim-tree/nvim-web-devicons',
        enabled = vim.g.have_nerd_font
      },
    },
    config = function()
      require('telescope').setup {
        extensions = {
          ['ui-select'] = {
            require('telescope.themes').get_dropdown(),
          },
        },
        defaults = {
          file_ignore_patterns = {
            "%.next",
            ".git/",
            ".terragrunt/",
            "node_modules/",
            ".gsutil/",
            ".npm",
            "target/",
          }
        }
      }

      pcall(require('telescope').load_extension, 'fzf')
      pcall(require('telescope').load_extension, 'ui-select')


      local builtin = require 'telescope.builtin'

      vim.keymap.set('n', '<leader>fh', builtin.help_tags, { desc = '[F]ind [H]elp' })
      vim.keymap.set('n', '<leader>fk', builtin.keymaps, { desc = '[F]ind [K]eymaps' })
      vim.keymap.set('n', '<leader>fs', builtin.builtin, { desc = '[F]ind [S]elect Telescope' })
      vim.keymap.set('n', '<leader>fw', builtin.grep_string, { desc = '[F]ind current [W]ord' })
      vim.keymap.set('n', '<leader>fg', builtin.live_grep, { desc = '[F]ind by [G]rep' })
      vim.keymap.set('n', '<leader>fd', builtin.diagnostics, { desc = '[F]ind [D]iagnostics' })
      vim.keymap.set('n', '<leader>fr', builtin.resume, { desc = '[F]ind [R]esume' })
      vim.keymap.set('n', '<leader>f.', builtin.oldfiles, { desc = '[F]ind Recent Files ("." for repeat)' })
      vim.keymap.set('n', '<leader><leader>', builtin.buffers, { desc = '[ ] Find existing buffers' })
      vim.keymap.set("n", "<leader>d", ":bd<CR>")

      local actions = require 'telescope.actions'

      -- <C-p> closes the picker instead of moving the selection, so the
      -- same key toggles find_files open and shut.
      local find_files = function()
        builtin.find_files {
          hidden = true,
          attach_mappings = function(_, map)
            map({ 'i', 'n' }, '<C-p>', actions.close)
            return true
          end,
        }
      end

      vim.keymap.set('n', '<leader>ff', find_files, { desc = '[Find] [F]iles', silent = true, noremap = true })
      vim.keymap.set('n', '<C-p>', find_files, { desc = '[Find] [F]iles', silent = true, noremap = true })

      vim.keymap.set('n', '<leader>/', function()
        builtin.current_buffer_fuzzy_find(require('telescope.themes').get_dropdown {
          winblend = 10,
          previewer = false,
        })
      end, { desc = '[/] Fuzzily search in current buffer' })

      vim.keymap.set('n', '<leader>s/', function()
        builtin.live_grep {
          grep_open_files = true,
          prompt_title = 'Live Grep in Open Files',
        }
      end, { desc = '[F]ind [/] in Open Files' })

      vim.keymap.set('n', '<leader>fn', function()
        builtin.find_files { cwd = vim.fn.stdpath 'config' }
      end, { desc = '[F]ind [N]eovim files' })
    end,
  },
  {
    "j-hui/fidget.nvim",
    opts = {},
  },
  -- LSP
  {
    "williamboman/mason.nvim",
    config = function()
      require "mason".setup {}
    end

  },
  {
    "williamboman/mason-lspconfig.nvim",
    config = function()
      require("mason-lspconfig").setup {
        ensure_installed = has_cc and { "lua_ls", "terraformls", "gopls", "ruff", "rust_analyzer" } or {},
        -- rustaceanvim starts rust-analyzer; a second client from here would duplicate it
        automatic_enable = { exclude = { "rust_analyzer" } },
      }
    end
  },
  {
    "neovim/nvim-lspconfig",
    config = function()
      -- Setup language servers.
      local capabilities = require('cmp_nvim_lsp').default_capabilities()
      -- Go
      vim.lsp.config['gopls'] = {
        capabilities = capabilities
      }
      vim.lsp.enable("gopls")

      -- Bash LSP
      local configs = require "lspconfig.configs"
      if not configs.bash_lsp and vim.fn.executable "bash-language-server" == 1 then
        configs.bash_lsp = {
          capabilities = capabilities,
          default_config = {
            cmd = { "bash-language-server", "start" },
            filetypes = { "sh" },
            root_dir = require("lspconfig").util.find_git_ancestor,
            init_options = {
              settings = {
                args = {},
              },
            },
          },
        }
        vim.lsp.enable('bash_lsp')
      end

      if configs.bash_lsp then
        vim.lsp.config['bash_lsp'] = {
          capabilities = capabilities
        }
      end

      -- Ruff for Python
      if not configs.ruff_lsp and vim.fn.executable "ruff-lsp" == 1 then
        configs.ruff_lsp = {
          capabilities = capabilities,
          default_config = {
            cmd = { "ruff-lsp" },
            filetypes = { "python" },
            root_dir = require("lspconfig").util.find_git_ancestor,
            init_options = {
              settings = {
                args = {},
              },
            },
          },
        }
      end
      if configs.ruff_lsp then
        vim.lsp.config['ruff_lsp'] = { capabilities = capabilities }
      end

      vim.lsp.config['lua_ls'] = {
        capabilities = capabilities,
        settings = {
          Lua = {
            runtime = {
              -- Tell the language server which version of Lua you're using (most likely LuaJIT in the case of Neovim)
              version = "LuaJIT",
              path = vim.split(package.path, ";"),
            },
            diagnostics = {
              -- Get the language server to recognize the `vim` global
              globals = { "vim" },
            },
            workspace = {
              -- Make the server aware of Neovim runtime files and plugins
              library = { vim.env.VIMRUNTIME },
              checkThirdParty = false,
            },
            telemetry = {
              enable = false,
            },
          },
        },
      }

      -- Prototbuf LSP
      vim.lsp.config('buf-lsp', {
        cmd = { 'buf', 'lsp', 'serve' },
        filetypes = { 'proto' },
        root_markers = { 'buf.yaml', '.git' },
      })
      vim.lsp.enable('buf-lsp')

      -- Teraform LSP
      vim.lsp.config['terraformls'] = {
        filetypes = { "terraform", "tf", "hcl" },
        capabilities = capabilities,
      }
      vim.lsp.enable('terraformls')

      -- Global mappings.
      -- See `:help vim.diagnostic.*` for documentation on any of the below functions
      vim.keymap.set("n", "<leader>e", vim.diagnostic.open_float,
        { desc = "Show diagnostics in a floating window" })
      vim.keymap.set('n', '[d', function()
        vim.diagnostic.jump({ count = -1, float = true })
      end, { desc = "Move to the previous diagnostic" })
      vim.keymap.set('n', ']d', function()
        vim.diagnostic.jump({ count = 1, float = true })
      end, { desc = "Move to the next diagnostic" })
      vim.keymap.set("n", "<leader>q", vim.diagnostic.setloclist,
        { desc = "Add buffer diagnostics to the location list" })

      vim.diagnostic.config({ virtual_text = true, float = { border = "rounded" } })

      -- Use LspAttach autocommand to only map the following keys
      -- after the language server attaches to the current buffer
      vim.api.nvim_create_autocmd("LspAttach", {
        group = vim.api.nvim_create_augroup("UserLspConfig", {}),
        callback = function(ev)
          -- Enable completion triggered by <c-x><c-o>
          vim.bo[ev.buf].omnifunc = "v:lua.vim.lsp.omnifunc"

          vim.api.nvim_create_autocmd("BufWritePre", {
            buffer = ev.buf,
            callback = function()
              vim.lsp.buf.format { async = false }
            end,
          })


          local opts = function(desc)
            if desc == nil or desc == "" then
              return { buffer = ev.buf }
            end
            return { buffer = ev.buf, desc = desc }
          end


          -- Buffer local mappings.
          -- See `:help vim.lsp.*` for documentation on any of the below functions
          -- {desc = "Goto to the declaration of the symbol under the cursor"}
          vim.keymap.set("n", "gD", vim.lsp.buf.declaration,
            opts("Goto to the declaration of the symbol under the cursor"))
          vim.keymap.set("n", "gd", vim.lsp.buf.definition,
            opts("Goto to the definition of the symbol under the cursor"))

          vim.keymap.set("n", "gi", vim.lsp.buf.implementation,
            opts("Goto the implementation of the symbol under the cursor"))
          vim.keymap.set("n", "<C-k>", function() vim.lsp.buf.signature_help({ border = "rounded" }) end,
            opts("Display signature help for symbol under cursor"))
          vim.keymap.set("n", "<leader>wa", vim.lsp.buf.add_workspace_folder, opts("Add folder to workspace"))
          vim.keymap.set("n", "<leader>wr", vim.lsp.buf.remove_workspace_folder,
            opts("Remove folder from workspace"))
          vim.keymap.set("n", "<leader>wl", function()
            print(vim.inspect(vim.lsp.buf.list_workspace_folders()))
          end, opts("List workspace folders"))
          --vim.keymap.set('n', '<space>D', vim.lsp.buf.type_definition, opts)
          vim.keymap.set("n", "<leader>r", vim.lsp.buf.rename, opts("Rename symbol under cursor"))
          vim.keymap.set({ "n", "v" }, "<leader>a", vim.lsp.buf.code_action, opts("Select a code action"))
          vim.keymap.set("n", "gr", vim.lsp.buf.references, opts("List references to symbol under cursor"))

          local client = vim.lsp.get_client_by_id(ev.data.client_id)

          -- When https://neovim.io/doc/user/lsp.html#lsp-inlay_hint stabilizes
          -- *and* there's some way to make it only apply to the current line.
          -- if client.server_capabilities.inlayHintProvider then
          --     vim.lsp.inlay_hint(ev.buf, true)
          -- end

          -- None of this semantics tokens business.
          -- https://www.reddit.com/r/neovim/comments/143efmd/is_it_possible_to_disable_treesitter_completely/
          if client ~= nil then
            client.server_capabilities.semanticTokensProvider = nil
          end
        end,
      })
    end,
  },
  {
    'mrcjkb/rustaceanvim',
    version = '^9',
    lazy = false,
    config = function()
      vim.g.rustaceanvim = {
        tools = {
          float_win_config = {
            auto_focus = true,
            border = 'rounded',
          },
        },
        server = {
          -- the rustup proxy runs the rust-analyzer of the toolchain that the project pins, and old ones panic
          -- (1.98.1: `should have ExpressionStore::expr_only`); the Mason one is the latest release
          cmd = function()
            local mason_ra = vim.fn.stdpath("data") .. "/mason/bin/rust-analyzer"
            return { vim.fn.executable(mason_ra) == 1 and mason_ra or "rust-analyzer" }
          end,
          -- per-project settings stay in a private file, not in git: {"<project root>": {"cargo": {...}}}
          settings = function(project_root, default_settings)
            local file = vim.fn.stdpath("data") .. "/rust-analyzer-projects.json"
            local per_project = vim.fn.filereadable(file) == 1 and
                vim.json.decode(table.concat(vim.fn.readfile(file), "\n")) or {}
            return vim.tbl_deep_extend("force", default_settings, { ["rust-analyzer"] = per_project[project_root] or {} })
          end,
          on_attach = function()
            local bufnr = vim.api.nvim_get_current_buf()
            vim.keymap.set(
              "n",
              "<leader>a",
              function()
                vim.cmd.RustLsp('codeAction')
              end,
              { silent = true, buffer = bufnr }
            )
            vim.keymap.set(
              "n",
              "K",
              function()
                vim.cmd.RustLsp({ 'hover', 'actions' })
              end,
              { silent = true, buffer = bufnr }
            )
          end,
        },
      }
    end

  },
  -- LSP-based code-completion
  {
    "hrsh7th/nvim-cmp",
    -- load cmp on InsertEnter
    event = "InsertEnter",
    -- these dependencies will only be loaded when cmp loads
    -- dependencies are always lazy-loaded unless specified otherwise
    dependencies = {
      "neovim/nvim-lspconfig",
      "hrsh7th/cmp-nvim-lsp",
      "hrsh7th/cmp-buffer",
      "hrsh7th/cmp-path",
      "hrsh7th/cmp-cmdline",
      "hrsh7th/vim-vsnip",
      "onsails/lspkind.nvim",
    },
    config = function()
      local cmp = require "cmp"
      local types = require "cmp.types"

      -- Custom comparator: field > function/method > snippet > rest
      local kind_priority = {
        [types.lsp.CompletionItemKind.Field] = 1,
        [types.lsp.CompletionItemKind.Property] = 1,
        [types.lsp.CompletionItemKind.Variable] = 2,
        [types.lsp.CompletionItemKind.Method] = 3,
        [types.lsp.CompletionItemKind.Function] = 3,
        [types.lsp.CompletionItemKind.Constructor] = 3,
        [types.lsp.CompletionItemKind.Snippet] = 4,
      }
      local default_priority = 5
      local function kind_comparator(entry1, entry2)
        local p1 = kind_priority[entry1:get_kind()] or default_priority
        local p2 = kind_priority[entry2:get_kind()] or default_priority
        if p1 ~= p2 then
          return p1 < p2
        end
        return nil
      end

      cmp.setup {
        completion = {
          keyword_length = 1,
        },
        window = {
          completion = cmp.config.window.bordered(),
          documentation = cmp.config.window.bordered(),
        },
        sorting = {
          priority_weight = 2,
          comparators = {
            kind_comparator,
            cmp.config.compare.offset,
            cmp.config.compare.exact,
            cmp.config.compare.score,
            cmp.config.compare.recently_used,
            cmp.config.compare.locality,
            cmp.config.compare.kind,
            cmp.config.compare.length,
            cmp.config.compare.order,
          },
        },
        formatting = {
          format = function(entry, vim_item)
            vim_item = require("lspkind").cmp_format({
              mode = "symbol_text",
              maxwidth = 50,
              ellipsis_char = "...",
            })(entry, vim_item)
            vim_item.menu = ""
            return vim_item
          end,
        },
        snippet = {
          -- REQUIRED by nvim-cmp. get rid of it once we can
          expand = function(args)
            vim.fn["vsnip#anonymous"](args.body)
          end,
        },
        mapping = cmp.mapping.preset.insert {
          ["<C-b>"] = cmp.mapping.scroll_docs(-4),
          ["<C-f>"] = cmp.mapping.scroll_docs(4),
          ["<C-Space>"] = cmp.mapping.complete(),
          ["<C-e>"] = cmp.mapping.abort(),
          -- Accept currently selected item.
          -- Set `select` to `false` to only confirm explicitly selected items.
          --
          ['<CR>'] = cmp.mapping.confirm({
            behavior = cmp.ConfirmBehavior.Replace,
            select = true,
          })
        },
        sources = cmp.config.sources({
          {
            name = "nvim_lsp",
            keyword_length = 1,
          },
        }, {
          { name = "path" },
        }, {
          { name = 'vsnip' },
        }),
        experimental = {
          ghost_text = true,
        },
      }


      -- Enable completing paths in :
      cmp.setup.cmdline(":", {
        sources = cmp.config.sources {
          { name = "path" },
        },
      })
    end,
  },
  -- GitHub Copilot
  {
    "zbirenbaum/copilot.lua",
    cond = has_cc,
    event = "InsertEnter",
    config = function()
      require("copilot").setup({
        suggestion = {
          enabled = true,
          auto_trigger = true,
          keymap = {
            accept = "<M-CR>",
            next = "<M-]>",
            prev = "<M-[>",
            dismiss = "<C-]>",
          },
        },
        panel = {
          enabled = false,
          keymap = { open = false },
        },
        filetypes = {
          c = true,
          lua = true,
          vim = true,
          vimdoc = true,
          query = true,
          go = true,
          python = true,
          bash = true,
          yaml = true,
          helm = true,
          terraform = true,
          hcl = true,
          rust = true,
        },
      })
    end,
  },
  -- language support
  -- terraform
  {
    "hashivim/vim-terraform",
    ft = { "terraform" },
  },
  -- svelte
  {
    "evanleck/vim-svelte",
    ft = { "svelte" },
  },
  -- toml
  "cespare/vim-toml",
  -- yaml
  {
    "cuducos/yaml.nvim",
    ft = { "yaml" },
    dependencies = {
      "nvim-treesitter/nvim-treesitter",
    },
  },
  -- rust
  {
    "rust-lang/rust.vim",
    ft = { "rust" },
    config = function()
      vim.g.rustfmt_autosave = 0
      vim.g.rustfmt_emit_files = 1
      vim.g.rustfmt_fail_silently = 0
      vim.g.rust_clip_command = "wl-copy"
    end,
  },
  -- fish
  "khaveesh/vim-fish-syntax",
  -- markdown
  {
    "plasticboy/vim-markdown",
    ft = { "markdown" },
    dependencies = {
      "godlygeek/tabular",
    },
    config = function()
      -- never ever fold!
      vim.g.vim_markdown_folding_disabled = 1
      -- support front-matter in .md files
      vim.g.vim_markdown_frontmatter = 1
      -- 'o' on a list item should insert at same level
      vim.g.vim_markdown_new_list_item_indent = 0
      -- don't add bullets when wrapping:
      -- https://github.com/preservim/vim-markdown/issues/232
      vim.g.vim_markdown_auto_insert_bullets = 0
    end,
  },
}

-- Load base46 compiled highlights (must be after lazy.setup)
for _, v in ipairs(vim.fn.readdir(vim.g.base46_cache)) do
  dofile(vim.g.base46_cache .. v)
end

-- Buffer-local colors survive NvChad reloading base46's ANSI defaults.
vim.api.nvim_create_autocmd("TermOpen", {
  group = vim.api.nvim_create_augroup("theme_terminal_colors", { clear = true }),
  callback = function(args)
    local ok_cfg, nvconfig = pcall(require, "nvconfig")
    if not ok_cfg then return end
    local ok_theme, theme = pcall(require, "themes." .. nvconfig.base46.theme)
    if ok_theme and theme.term_colors then
      for i, c in ipairs(theme.term_colors) do
        vim.b[args.buf]["terminal_color_" .. (i - 1)] = c
      end
    end
  end,
})
