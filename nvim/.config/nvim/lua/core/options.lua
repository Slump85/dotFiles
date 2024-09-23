local opt = vim.opt

-- Session Management
opt.sessionoptions="blank,buffers,curdir,folds,help,tabpages,winsize,winpos,terminal,localoptions"

-- Line Numbers
opt.number = true -- display line number
opt.relativenumber = true -- display relative line number
opt.numberwidth = 2 -- set width of line number

-- Tabs & Indentation
opt.tabstop = 2 -- insert 2 spaces instead of tab
opt.shiftwidth = 2 -- number of spaces for indentation
opt.expandtab = true -- replace tab into space
opt.autoindent = true
opt.smartindent = true -- enable smart indentation
opt.breakindent = true -- enable line breaking indentation
opt.signcolumn = "yes" -- always show sign column
vim.bo.softtabstop = 2

-- File
opt.undofile = true -- enable persistent undo
opt.timeoutlen = 1000 -- set timeout for mapped sequence
opt.updatetime = 100 -- set faster completion

-- Line Wrapping
opt.wrap = false

-- Search Settings
opt.ignorecase = true -- ignore case in search
opt.smartcase = true
opt.hlsearch = true -- highlight all matches in search

-- Cursor Line
opt.cursorline = true -- highlight current line

-- Appearance
opt.termguicolors = true
opt.background = "dark"
opt.signcolumn = "yes"

-- Backspace
opt.backspace = "indent,eol,start"

-- Clipboard
opt.clipboard:append("unnamedplus")

-- Split Windows
opt.splitright = true
opt.splitbelow = true

-- Consider - as part of keyword
opt.iskeyword:append("-")

-- Disable the mouse while in nvim
opt.mouse = "a"

-- Folding
opt.foldlevel = 20
opt.foldmethod = "expr"
opt.foldexpr = "nvim_treesitter#foldexpr()" -- Utilize Treesitter folds

-- Scrolling
opt.scrolloff=10
opt.sidescrolloff=10

-- General Behavior
opt.showmode = false -- hide display mode
opt.fileencoding = "utf-8" -- set file encoding to utf-8
opt.conceallevel = 0 -- show conceallevel in markdown file
opt.backup = false -- disable backup creation
