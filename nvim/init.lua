vim.g.mapleader = " "

-- Display settings imported from ryoppippi/dotfiles.
vim.opt.termguicolors = true
vim.opt.number = true
vim.opt.relativenumber = true
vim.opt.cursorline = true
vim.opt.cursorcolumn = true
vim.opt.wrap = false
vim.opt.mouse = "a"
vim.opt.scrolloff = 4
vim.opt.splitright = true
vim.opt.splitbelow = true
vim.opt.pumblend = 10
vim.opt.laststatus = 0
vim.opt.showcmd = false
vim.api.nvim_create_autocmd({ "BufEnter", "WinEnter", "InsertLeave", "FocusGained" }, {
  callback = function()
    if vim.wo.number then
      vim.wo.relativenumber = true
      vim.wo.cursorcolumn = true
    end
  end,
})
vim.api.nvim_create_autocmd({ "BufLeave", "WinLeave", "InsertEnter", "FocusLost" }, {
  callback = function()
    vim.wo.relativenumber = false
    vim.wo.cursorcolumn = false
  end,
})

local function setup_view_and_search()
  if vim.fn.has("nvim-0.11") == 0 then
    vim.notify("The imported theme and search require Neovim 0.11+: use ~/.local/bin/nvim", vim.log.levels.WARN)
    return
  end
  local lazy_path = vim.fn.stdpath("data") .. "/lazy/lazy.nvim"
  if vim.fn.isdirectory(lazy_path) == 0 then
    local output = vim.fn.system({ "git", "clone", "--filter=blob:none", "--single-branch",
      "--branch=stable", "https://github.com/folke/lazy.nvim.git", lazy_path })
    if vim.v.shell_error ~= 0 then
      vim.notify("Could not install lazy.nvim: " .. output, vim.log.levels.ERROR)
      return
    end
  end
  vim.opt.rtp:prepend(lazy_path)
  require("lazy").setup({
    spec = {
      { "windwp/nvim-autopairs", event = "InsertEnter", opts = {} },
      {
        "hrsh7th/nvim-cmp",
        event = "InsertEnter",
        dependencies = {
          "hrsh7th/cmp-nvim-lsp",
          "hrsh7th/cmp-buffer",
          "hrsh7th/cmp-path",
          { "L3MON4D3/LuaSnip", version = "v2.*" },
          "saadparwaiz1/cmp_luasnip",
          "windwp/nvim-autopairs",
        },
        config = function()
          local cmp = require("cmp")
          local luasnip = require("luasnip")
          for _, filetype in ipairs({ "python", "cpp" }) do
            local path = vim.fn.stdpath("config") .. "/snippets/" .. filetype .. ".json"
            if vim.fn.filereadable(path) == 1 then
              local snippets = vim.json.decode(table.concat(vim.fn.readfile(path), "\n"))
              local parsed = {}
              for name, snippet in pairs(snippets) do
                local prefixes = type(snippet.prefix) == "table" and snippet.prefix or { snippet.prefix }
                for _, prefix in ipairs(prefixes) do
                  parsed[#parsed + 1] = luasnip.parser.parse_snippet({
                    trig = prefix, name = name, dscr = snippet.description,
                  }, type(snippet.body) == "table" and table.concat(snippet.body, "\n") or snippet.body)
                end
              end
              luasnip.add_snippets(filetype, parsed)
            end
          end
          cmp.setup({
            snippet = { expand = function(args) luasnip.lsp_expand(args.body) end },
            completion = { completeopt = "menu,menuone,noinsert" },
            preselect = cmp.PreselectMode.None,
            mapping = cmp.mapping.preset.insert({
              ["<C-Space>"] = cmp.mapping.complete(),
              ["<C-e>"] = cmp.mapping.abort(),
              ["<CR>"] = cmp.mapping.confirm({ select = true }),
              ["<Down>"] = cmp.mapping.select_next_item({ behavior = cmp.SelectBehavior.Select }),
              ["<Up>"] = cmp.mapping.select_prev_item({ behavior = cmp.SelectBehavior.Select }),
              ["<Tab>"] = cmp.mapping(function(fallback)
                if luasnip.expand_or_locally_jumpable() then
                  luasnip.expand_or_jump()
                elseif cmp.visible() then
                  cmp.select_next_item({ behavior = cmp.SelectBehavior.Select })
                else
                  fallback()
                end
              end, { "i", "s" }),
              ["<S-Tab>"] = cmp.mapping(function(fallback)
                if luasnip.locally_jumpable(-1) then luasnip.jump(-1) else fallback() end
              end, { "i", "s" }),
            }),
            sources = {
              { name = "nvim_lsp" },
              { name = "luasnip" },
              { name = "path" },
              { name = "buffer", keyword_length = 2 },
            },
            window = { documentation = cmp.config.window.bordered() },
          })
          cmp.event:on("confirm_done", require("nvim-autopairs.completion.cmp").on_confirm_done())
        end,
      },
      {
        "rebelot/kanagawa.nvim",
        commit = "bb85e4bfc8d89b0e62c8fa53ccdd13d12e2f77b3",
        lazy = false,
        priority = 1000,
        config = function()
          require("kanagawa").setup({
            transparent = true,
            overrides = function()
              return { StatusLine = { link = "Normal" }, StatusLineNC = { link = "Normal" } }
            end,
          })
          vim.cmd.colorscheme("kanagawa-dragon")
        end,
      },
      { "echasnovski/mini.icons", commit = "eab3e692d796d78ea6ffc978d8a380ff26fcf4e3", opts = {} },
      {
        "Bekaboo/dropbar.nvim",
        commit = "f7c6fa21e2a7c32576e7a1791774a3736987f467",
        event = { "BufReadPost", "BufNewFile" },
        keys = { { "<leader>h", function() require("dropbar.api").pick() end, desc = "Select a path component" } },
        opts = {
          bar = {
            enable = function(buf, win)
              return not vim.api.nvim_win_get_config(win).zindex
                and vim.bo[buf].buftype == ""
                and vim.api.nvim_buf_get_name(buf) ~= ""
                and vim.bo[buf].filetype ~= "oil"
                and vim.bo[buf].filetype ~= "netrw"
                and not vim.wo[win].diff
            end,
            pick = { pivots = "asdfghjklzxcvbnm,./qwertyuiop" },
          },
          sources = {
            path = {
              -- BufEnter follows each file's directory; keep the path visible across :cd.
              relative_to = vim.fn.expand("~"),
              modified = function(sym)
                return sym:merge({ icon = " ", name_hl = "DiffAdded", icon_hl = "DiffAdded" })
              end,
            },
          },
        },
      },
      {
        "stevearc/oil.nvim",
        commit = "d3733d933833a0e59b813ecec99341527adf0c28",
        dependencies = { "echasnovski/mini.icons" },
        cmd = "Oil",
        keys = { { "<leader>e", function() require("oil").open() end, desc = "Open Oil file browser" } },
        opts = {
          default_file_explorer = false,
          view_options = { show_hidden = true },
        },
      },
      {
        "folke/snacks.nvim",
        commit = "882c996cf28183f4d63640de0b4c02ec886d01f2",
        lazy = false,
        priority = 900,
        opts = {
          picker = {
            ui_select = true,
            follow = false,
            ignored = false,
            exclude = { ".git", "node_modules", ".venv", "venv", "__pycache__", ".cache", "dist", "build", "target" },
            formatters = { file = { filename_first = true, truncate = 400 } },
            sources = {
              files = { cmd = "rg", args = { "--one-file-system" } },
              grep = { args = { "--one-file-system" } },
            },
          },
        },
      },
    },
    concurrency = 1,
    checker = { enabled = false },
    change_detection = { notify = false },
    lockfile = vim.fn.stdpath("data") .. "/lazy-lock.json",
  })

  local function search_directory()
    local cwd = vim.uv.fs_realpath(vim.fn.getcwd()) or vim.fn.getcwd()
    if cwd == "/" or cwd == vim.fn.expand("~") or cwd == "/mnt"
        or cwd:match("^/mnt/[A-Za-z]/") or cwd:match("^/mnt/[A-Za-z]$") then
      vim.notify("Use :cd to choose a Linux project directory before searching", vim.log.levels.WARN)
      return
    end
    if vim.fn.executable("rg") ~= 1 then
      vim.notify("rg (ripgrep) is required for file and text search", vim.log.levels.WARN)
      return
    end
    return cwd
  end
  vim.keymap.set("n", ",,", function()
    local cwd = search_directory()
    if cwd then Snacks.picker.smart({ cwd = cwd, filter = { cwd = true } }) end
  end, { desc = "Find files" })
  vim.keymap.set("n", ",<Space>", function()
    local cwd = search_directory()
    if cwd then Snacks.picker.grep({ cwd = cwd, hidden = true }) end
  end, { desc = "Search text in files" })
end
setup_view_and_search()

-- Draw a guide at each four-space indentation level (including Python).
vim.opt.list = true
vim.opt.listchars = { tab = "│ ", leadmultispace = "│   ", trail = "·" }
local function highlight_indent_guides()
  vim.api.nvim_set_hl(0, "Whitespace", { fg = "#8a9bb0", ctermfg = 246 })
end
highlight_indent_guides()
vim.api.nvim_create_autocmd("ColorScheme", { callback = highlight_indent_guides })
vim.api.nvim_create_autocmd("FileType", {
  pattern = { "python", "cpp" },
  callback = function()
    vim.bo.expandtab = true
    vim.bo.shiftwidth = 4
    vim.bo.softtabstop = 4
    vim.bo.tabstop = 4
  end,
})

-- Pyright supplies type-aware method completion and documentation.
local warned_missing_pyright = false
vim.api.nvim_create_autocmd("FileType", {
  pattern = "python",
  callback = function(args)
    if vim.fn.executable("pyright-langserver") ~= 1 then
      if not warned_missing_pyright then
        warned_missing_pyright = true
        vim.notify("Python docs require Pyright: npm install --global pyright", vim.log.levels.WARN)
      end
      return
    end
    local directory = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(args.buf), ":p:h")
    -- Stop before the home repository so loose scripts cannot scan the whole home.
    local marker = vim.fs.find({ "pyrightconfig.json", "pyproject.toml", "setup.py", ".git" }, {
      path = directory, upward = true, stop = vim.fn.expand("~"),
    })[1]
    local root = marker and vim.fs.dirname(marker) or directory
    local environment = vim.env.VIRTUAL_ENV or (root .. "/.venv")
    local python = environment .. "/bin/python"
    vim.lsp.start({
      name = "pyright",
      cmd = { "pyright-langserver", "--stdio" },
      root_dir = root,
      capabilities = require("cmp_nvim_lsp").default_capabilities(),
      settings = {
        python = {
          pythonPath = vim.fn.executable(python) == 1 and python or nil,
          analysis = { diagnosticMode = "openFilesOnly", autoSearchPaths = true },
        },
      },
      on_attach = function(_, buf)
        vim.keymap.set("n", "K", vim.lsp.buf.hover, {
          buffer = buf, desc = "Show Python documentation",
        })
        vim.keymap.set("i", "<C-k>", vim.lsp.buf.signature_help, {
          buffer = buf, desc = "Show Python function parameters",
        })
      end,
    })
  end,
})
-- Match Python's completion and documentation controls for C++.
local warned_missing_clangd = false
vim.api.nvim_create_autocmd("FileType", {
  pattern = "cpp",
  callback = function(args)
    if vim.fn.executable("clangd") ~= 1 then
      if not warned_missing_clangd then
        warned_missing_clangd = true
        vim.notify("C++ completion and docs require clangd: sudo apt install clangd", vim.log.levels.WARN)
      end
      return
    end
    local directory = vim.fn.fnamemodify(vim.api.nvim_buf_get_name(args.buf), ":p:h")
    local marker = vim.fs.find({ "compile_commands.json", "compile_flags.txt", ".clangd", "CMakeLists.txt", ".git" }, {
      path = directory, upward = true, stop = vim.fn.expand("~"),
    })[1]
    vim.lsp.start({
      name = "clangd",
      cmd = { "clangd", "--background-index=false", "-j=1", "--header-insertion=never" },
      root_dir = marker and vim.fs.dirname(marker) or directory,
      capabilities = require("cmp_nvim_lsp").default_capabilities(),
      init_options = { fallbackFlags = { "-std=c++17" } },
      on_attach = function(_, buf)
        vim.keymap.set("n", "K", vim.lsp.buf.hover, {
          buffer = buf, desc = "Show C++ documentation",
        })
        vim.keymap.set("i", "<C-k>", vim.lsp.buf.signature_help, {
          buffer = buf, desc = "Show C++ function parameters",
        })
      end,
    })
  end,
})
-- One debounced timer also works in Visual mode, unlike CursorHold/CursorHoldI.
local hover_timer = vim.uv.new_timer()
local hover_group = vim.api.nvim_create_augroup("IdleDocumentation", { clear = true })
vim.api.nvim_create_autocmd({ "CursorMoved", "CursorMovedI", "TextChanged", "TextChangedI",
  "ModeChanged", "BufEnter", "LspAttach" }, {
  group = hover_group,
  callback = function()
    hover_timer:stop()
    local mode = vim.fn.mode()
    if not (mode == "n" or mode == "i" or mode == "v" or mode == "V" or mode == "\22")
        or vim.bo.buftype ~= "" then return end
    local buf, win = vim.api.nvim_get_current_buf(), vim.api.nvim_get_current_win()
    local cursor = vim.api.nvim_win_get_cursor(win)
    local tick = vim.api.nvim_buf_get_changedtick(buf)
    hover_timer:start(1000, 0, vim.schedule_wrap(function()
      if vim.api.nvim_get_current_win() ~= win or vim.api.nvim_get_current_buf() ~= buf
          or vim.fn.mode() ~= mode or vim.api.nvim_buf_get_changedtick(buf) ~= tick
          or not vim.deep_equal(vim.api.nvim_win_get_cursor(win), cursor) then return end
      local ok, cmp = pcall(require, "cmp")
      if vim.fn.pumvisible() == 1 or (ok and cmp.visible()) then return end
      if #vim.lsp.get_clients({ bufnr = buf, method = "textDocument/hover" }) == 0 then return end
      vim.lsp.buf.hover({
        silent = true, focus = false, focusable = false, border = "rounded",
        max_width = 80, max_height = 20,
        close_events = { "CursorMoved", "CursorMovedI", "InsertCharPre", "ModeChanged", "BufLeave" },
      })
    end))
  end,
})
vim.api.nvim_create_autocmd("VimLeavePre", {
  group = hover_group,
  callback = function() hover_timer:stop(); hover_timer:close() end,
})
local function jump_netrw_directory(direction)
  local lines = vim.api.nvim_buf_get_lines(0, 0, -1, false)
  local row = vim.api.nvim_win_get_cursor(0)[1]
  local remaining = vim.v.count1
  for candidate = row + direction, direction > 0 and #lines or 1, direction do
    local line = lines[candidate]
    if line:match("^| .*/$") then
      local column = 1
      while line:sub(column, column + 1) == "| " do column = column + 2 end
      vim.api.nvim_win_set_cursor(0, { candidate, column - 1 })
      remaining = remaining - 1
      if remaining == 0 then return end
    end
  end
end
vim.api.nvim_create_autocmd("FileType", {
  pattern = "netrw",
  callback = function(args)
    vim.opt_local.list = false
    vim.keymap.set("n", "{", function() jump_netrw_directory(-1) end, {
      buffer = args.buf, silent = true, desc = "Jump to the previous directory",
    })
    vim.keymap.set("n", "}", function() jump_netrw_directory(1) end, {
      buffer = args.buf, silent = true, desc = "Jump to the next directory",
    })
  end,
})
-- Expand netrw directories in place; follow the directory of an opened file.
vim.g.netrw_keepdir = 1
vim.g.netrw_liststyle = 3
vim.api.nvim_create_autocmd("DirChanged", {
  pattern = "global",
  callback = function(args)
    local directory = args.file
    vim.schedule(function()
      for _, win in ipairs(vim.api.nvim_list_wins()) do
        if vim.api.nvim_win_is_valid(win)
            and vim.bo[vim.api.nvim_win_get_buf(win)].filetype == "netrw" then
          vim.api.nvim_win_call(win, function()
            if vim.fn.getcwd() == directory and vim.w.netrw_treetop ~= directory then
              vim.cmd("Ntree " .. vim.fn.fnameescape(directory))
            end
          end)
        end
      end
    end)
  end,
})
vim.api.nvim_create_autocmd("BufEnter", {
  callback = function(args)
    local cwd_at_enter = vim.fn.getcwd()
    vim.schedule(function()
      if vim.fn.getcwd() ~= cwd_at_enter or not vim.api.nvim_buf_is_valid(args.buf)
          or vim.api.nvim_get_current_buf() ~= args.buf
          or vim.bo[args.buf].buftype ~= ""
          or vim.bo[args.buf].filetype == "netrw" then
        return
      end
      local name = vim.api.nvim_buf_get_name(args.buf)
      if name == "" then return end
      local directory = vim.fn.fnamemodify(name, ":p:h")
      if vim.fn.isdirectory(directory) == 1 then vim.api.nvim_set_current_dir(directory) end
    end)
  end,
})
vim.keymap.set("n", "<leader>y", "<Cmd>%y+<CR>", {
  desc = "Copy the whole file to the system clipboard",
})
vim.keymap.set("n", "-", function()
  local filename = vim.api.nvim_buf_get_name(0)
  vim.cmd.Explore()
  if filename == "" or vim.bo.filetype ~= "netrw" or not vim.w.netrw_treetop then return end
  -- :Explore resets the cursor to the banner; select the file we came from.
  local parents = { [0] = vim.w.netrw_treetop:gsub("/$", "") }
  for row, line in ipairs(vim.api.nvim_buf_get_lines(0, 0, -1, false)) do
    local depth, column = 0, 1
    while line:sub(column, column + 1) == "| " do
      depth, column = depth + 1, column + 2
    end
    if depth > 0 and parents[depth - 1] then
      local entry = line:sub(column)
      local path = parents[depth - 1] .. "/" .. entry
      if entry:sub(-1) == "/" then parents[depth] = path:sub(1, -2) end
      if path == filename or path:gsub("[@*|=]$", "") == filename then
        vim.api.nvim_win_set_cursor(0, { row, column - 1 })
        return
      end
    end
  end
end, {
  desc = "Open netrw with the current file selected",
})

-- Open PDF pages in the local graphical viewer instead of reading binary data.
vim.api.nvim_create_autocmd("BufReadCmd", {
  pattern = { "*.pdf", "*.PDF" },
  callback = function(args)
    local path = vim.api.nvim_buf_get_name(args.buf)
    if vim.fn.executable("xpdf") ~= 1 then
      vim.notify("xpdf is required to view PDFs", vim.log.levels.ERROR)
      return
    end
    local job = vim.fn.jobstart({ "xpdf", path }, {
      detach = true,
      on_exit = function(_, code)
        if code ~= 0 then
          vim.schedule(function()
            vim.notify("xpdf exited with status " .. code .. ": " .. path, vim.log.levels.ERROR)
          end)
        end
      end,
    })
    if job <= 0 then
      vim.notify("Could not open PDF: " .. path, vim.log.levels.ERROR)
      return
    end
    vim.bo[args.buf].buftype = "nofile"
    vim.bo[args.buf].swapfile = false
    vim.schedule(function()
      if not vim.api.nvim_buf_is_valid(args.buf) then return end
      local was_current = vim.api.nvim_get_current_buf() == args.buf
      vim.api.nvim_buf_delete(args.buf, { force = true })
      if was_current and vim.api.nvim_buf_get_name(0) == "" then
        vim.cmd("Explore " .. vim.fn.fnameescape(vim.fn.fnamemodify(path, ":h")))
      end
    end)
  end,
})

-- Show Git changes in file buffers and in netrw's tree listing.
vim.api.nvim_set_hl(0, "GitMarkAdd", { default = true, fg = "#7fbf7f" })
vim.api.nvim_set_hl(0, "GitMarkChange", { default = true, fg = "#e5c07b" })
vim.api.nvim_set_hl(0, "GitMarkDelete", { default = true, fg = "#e06c75" })
vim.fn.sign_define("GitMarkAdd", { text = "+", texthl = "GitMarkAdd" })
vim.fn.sign_define("GitMarkChange", { text = "~", texthl = "GitMarkChange" })
vim.fn.sign_define("GitMarkDelete", { text = "_", texthl = "GitMarkDelete" })
local netrw_git_ns = vim.api.nvim_create_namespace("netrw_git_marks")
local git_buffers = {}
local netrw_ticks = {}
local netrw_pending = {}
local home_directory = vim.fn.expand("~"):gsub("/$", "")
-- Nerd Fonts glyphs, kept local so netrw and :cd completion need no plugin at startup.
local netrw_icons = {
  Folder = { "", "#82aaff" }, File = { "", "#aab2bf" },
  Code = { "", "#a9b7c6" }, Python = { "", "#4b8bbe" },
  Lua = { "", "#51a0cf" }, Markdown = { "", "#519aba" },
  PDF = { "", "#e06c75" }, Image = { "", "#d19a66" },
  Config = { "", "#6d8086" }, Archive = { "", "#d19a66" },
  Web = { "", "#e44d26" }, Rust = { "", "#dea584" },
  Go = { "", "#519aba" }, Audio = { "", "#c678dd" },
  Video = { "", "#c678dd" },
}
local extension_icons = {
  py = "Python", lua = "Lua", md = "Markdown", markdown = "Markdown", pdf = "PDF",
  png = "Image", jpg = "Image", jpeg = "Image", gif = "Image", svg = "Image", webp = "Image",
  json = "Config", yaml = "Config", yml = "Config", toml = "Config", ini = "Config",
  zip = "Archive", tar = "Archive", gz = "Archive", xz = "Archive", tgz = "Archive",
  html = "Web", htm = "Web", css = "Web", scss = "Web",
  rs = "Rust", go = "Go", mp3 = "Audio", wav = "Audio", mp4 = "Video", webm = "Video",
  js = "Code", jsx = "Code", ts = "Code", tsx = "Code", sh = "Code", fish = "Code",
  c = "Code", h = "Code", cpp = "Code", hpp = "Code", java = "Code", rb = "Code",
}
for name, icon in pairs(netrw_icons) do
  vim.api.nvim_set_hl(0, "NetrwIcon" .. name, { default = true, fg = icon[2] })
  vim.fn.sign_define("NetrwIcon" .. name, {
    text = icon[1], texthl = "NetrwIcon" .. name,
  })
end

local function git_lines(args)
  local lines = vim.fn.systemlist(args)
  return vim.v.shell_error == 0 and lines or nil
end

local function git_root(directory)
  if directory == home_directory then return nil end
  local result = git_lines({ "git", "-C", directory, "rev-parse", "--show-toplevel" })
  local root = result and result[1] or nil
  -- The home repository contains caches and other unrelated directories.
  return root ~= home_directory and root or nil
end

local function relative_path(root, path)
  if path:sub(1, #root + 1) ~= root .. "/" then return nil end
  return path:sub(#root + 2)
end

local function update_file_marks(buf, refresh_base)
  if not vim.api.nvim_buf_is_valid(buf) or vim.api.nvim_get_current_buf() ~= buf
      or vim.bo[buf].buftype ~= ""
      or vim.bo[buf].filetype == "netrw" then return end
  local path = vim.api.nvim_buf_get_name(buf)
  if path == "" or vim.fn.isdirectory(path) == 1 then return end
  if vim.api.nvim_buf_line_count(buf) > 20000 or vim.fn.getfsize(path) > 1024 * 1024 then return end

  local state = git_buffers[buf]
  if refresh_base or not state or state.path ~= path then
    local root = git_root(vim.fn.fnamemodify(path, ":h"))
    local relative = root and relative_path(root, path)
    local base = relative and vim.fn.system({ "git", "-C", root, "show", "HEAD:" .. relative })
    if vim.v.shell_error ~= 0 then base = nil end
    -- A missing HEAD entry is a new file, unless Git ignores it.
    if relative and not base then
      local ignored = git_lines({ "git", "-C", root, "check-ignore", relative })
      if not ignored then base = "" end
    end
    state = { path = path, base = base }
    git_buffers[buf] = state
  end

  vim.fn.sign_unplace("GitMarks", { buffer = buf })
  if not state.base then return end
  local current = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  local current_text = table.concat(current, "\n") .. (vim.bo[buf].endofline and "\n" or "")
  local ok, hunks = pcall(vim.diff, state.base, current_text,
    { result_type = "indices", algorithm = "histogram" })
  if not ok then return end
  local last_line = math.max(1, #current)
  for _, hunk in ipairs(hunks) do
    local old_count, new_start, new_count = hunk[2], hunk[3], hunk[4]
    local sign = old_count == 0 and "GitMarkAdd"
      or new_count == 0 and "GitMarkDelete" or "GitMarkChange"
    local first = new_count == 0 and math.min(math.max(1, new_start), last_line) or new_start
    local last = new_count == 0 and first or new_start + new_count - 1
    for line = first, math.min(last, last_line) do
      vim.fn.sign_place(0, "GitMarks", sign, buf, { lnum = line, priority = 8 })
    end
  end
  if vim.api.nvim_get_current_buf() == buf then vim.wo.signcolumn = "yes" end
end

local function netrw_git_status(tree_root)
  local files, directories = {}, {}
  local root = git_root(tree_root)
  if not root then return files, directories end
  local command = { "git", "-C", root, "status", "--porcelain=v1", "-z",
    "--untracked-files=all" }
  local subtree = relative_path(root, tree_root)
  if subtree then
    command[#command + 1] = "--"
    command[#command + 1] = subtree
  end
  local output = vim.fn.system(command)
  if vim.v.shell_error ~= 0 then return files, directories end
  -- Vimscript strings represent the NUL separators from Git as Ctrl-A.
  local entries = vim.split(output, "\1", { plain = true })

  local index = 1
  while index <= #entries do
    local entry = entries[index]
    local status = entry:sub(1, 2)
    local path = entry:sub(4)
    if status:match("[RC]") then index = index + 1 end -- -z puts the old name next.
    local within_tree = relative_path(tree_root, root .. "/" .. path)
    if within_tree then
      local kind = status == "??" and "?" or status:match("[MADRCU]") or "M"
      files[within_tree] = kind
      local parent = within_tree:match("^(.*)/[^/]+$")
      while parent do
        directories[parent] = true
        parent = parent:match("^(.*)/[^/]+$")
      end
    end
    index = index + 1
  end
  return files, directories
end

local function update_netrw_marks(buf, force)
  if not vim.api.nvim_buf_is_valid(buf) or vim.api.nvim_get_current_buf() ~= buf
      or vim.bo[buf].filetype ~= "netrw" then return end
  local tick = vim.api.nvim_buf_get_changedtick(buf)
  if not force and netrw_ticks[buf] == tick then return end
  netrw_ticks[buf] = tick
  vim.api.nvim_buf_clear_namespace(buf, netrw_git_ns, 0, -1)
  vim.fn.sign_unplace("NetrwIcons", { buffer = buf })

  local tree_root = vim.w.netrw_treetop
  if not tree_root or tree_root == "" then return end
  tree_root = tree_root:gsub("/$", "")
  local files, directories = netrw_git_status(tree_root)

  local parents = {}
  for row, line in ipairs(vim.api.nvim_buf_get_lines(buf, 0, -1, false)) do
    local prefix, name = line:match("^([| ]+)([^| ].*)$")
    if prefix and prefix:find("|", 1, true) then
      local depth = select(2, prefix:gsub("|", ""))
      local is_directory = name:sub(-1) == "/"
      name = name:gsub("[/@*|=]$", "")
      local parent = depth > 1 and parents[depth - 1] or nil
      local path = parent and parent .. "/" .. name or name
      if is_directory then parents[depth] = path end
      local extension = name:match("%.([^%.]+)$")
      local icon = is_directory and "Folder"
        or extension and extension_icons[extension:lower()] or "File"
      vim.fn.sign_place(0, "NetrwIcons", "NetrwIcon" .. icon, buf,
        { lnum = row, priority = 1 })
      local kind = is_directory and directories[path] and "●" or files[path]
      if kind then
        local hl = (kind == "?" or kind == "A") and "GitMarkAdd"
          or kind == "D" and "GitMarkDelete" or "GitMarkChange"
        vim.api.nvim_buf_set_extmark(buf, netrw_git_ns, row - 1, 0, {
          virt_text = { { " " .. kind, hl } }, virt_text_pos = "eol",
        })
      end
    end
  end
  vim.wo.signcolumn = "yes"
end

local function queue_netrw_marks(buf, force)
  if not vim.api.nvim_buf_is_valid(buf) or vim.bo[buf].filetype ~= "netrw" then return end
  if netrw_pending[buf] then
    netrw_pending[buf].force = netrw_pending[buf].force or force
    return
  end
  netrw_pending[buf] = { force = force }
  vim.defer_fn(function()
    local pending = netrw_pending[buf]
    netrw_pending[buf] = nil
    if pending then update_netrw_marks(buf, pending.force) end
  end, 150)
end

vim.api.nvim_create_autocmd({ "BufEnter", "BufWritePost", "FocusGained" }, {
  callback = function(args)
    vim.schedule(function()
      if not vim.api.nvim_buf_is_valid(args.buf) then return end
      if vim.bo[args.buf].filetype == "netrw" then
        queue_netrw_marks(args.buf, true)
      else
        update_file_marks(args.buf, true)
      end
    end)
  end,
})
vim.api.nvim_create_autocmd("FileType", {
  pattern = "netrw",
  callback = function(args)
    queue_netrw_marks(args.buf, true)
  end,
})
vim.api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
  callback = function(args)
    if vim.bo[args.buf].filetype == "netrw" then
      queue_netrw_marks(args.buf, false)
    else
      local tick = vim.api.nvim_buf_get_changedtick(args.buf)
      vim.defer_fn(function()
        if vim.api.nvim_buf_is_valid(args.buf)
            and vim.api.nvim_buf_get_changedtick(args.buf) == tick then
          update_file_marks(args.buf, false)
        end
      end, 120)
    end
  end,
})
vim.api.nvim_create_autocmd("CursorMoved", {
  callback = function(args)
    if vim.bo[args.buf].filetype == "netrw"
        and netrw_ticks[args.buf] ~= vim.api.nvim_buf_get_changedtick(args.buf) then
      queue_netrw_marks(args.buf, false)
    end
  end,
})
vim.api.nvim_create_autocmd("BufWipeout", {
  callback = function(args)
    git_buffers[args.buf] = nil
    netrw_ticks[args.buf] = nil
    netrw_pending[args.buf] = nil
  end,
})

-- Pick a directory from :cd with fzf.  :cd hoge/<Tab> searches below hoge.
local function fzf_cd(argument)
  if vim.fn.executable("fzf") ~= 1 then
    vim.notify("fzf is required for :cd completion", vim.log.levels.WARN)
    return
  end

  local parent, query = argument:match("^(.*)/([^/]*)$")
  local root = parent or "."
  query = query or argument
  if root == "" then root = "/" end
  root = vim.fn.expand(root)
  if vim.fn.isdirectory(root) ~= 1 then
    vim.notify("Not a directory: " .. root, vim.log.levels.WARN)
    return
  end

  local output = vim.fn.tempname()
  local width = math.max(1, math.floor(vim.o.columns * 0.8))
  local height = math.max(1, math.floor(vim.o.lines * 0.6))
  local buffer = vim.api.nvim_create_buf(false, true)
  local window = vim.api.nvim_open_win(buffer, true, {
    relative = "editor",
    row = math.floor((vim.o.lines - height) / 2),
    col = math.floor((vim.o.columns - width) / 2),
    width = width,
    height = height,
    style = "minimal",
    border = "single",
  })

  local script = [[
find "$1" -mindepth 1 -maxdepth 6 \( -name .git -o -name node_modules -o -name .venv -o -name dist -o -name build \) -prune -o -type d -print |
  sed 's/^/ /' | fzf --nth=2.. --scheme=path --query "$3" --prompt='cd> ' > "$2"
]]
  vim.fn.termopen({ "sh", "-c", script, "sh", root, output, query }, {
    on_exit = function()
      vim.schedule(function()
        if vim.api.nvim_win_is_valid(window) then vim.api.nvim_win_close(window, true) end
        local selection = vim.fn.filereadable(output) == 1 and vim.fn.readfile(output)[1] or nil
        local selected = selection and selection:match("^ (.*)$")
        vim.fn.delete(output)
        if selected and selected ~= "" then vim.api.nvim_set_current_dir(selected) end
      end)
    end,
  })
  vim.cmd.startinsert()
end

vim.opt.clipboard = "unnamedplus"

vim.keymap.set("c", "<Tab>", function()
  if vim.fn.getcmdtype() ~= ":" then return "<Tab>" end
  local line = vim.fn.getcmdline()
  local command, argument = line:match("^%s*(%a+)%s*(.*)$")
  if command ~= "cd" or vim.fn.getcmdpos() ~= #line + 1 then return "<Tab>" end
  vim.schedule(function() fzf_cd(argument) end)
  return "<C-c>"
end, { expr = true, desc = "Select a directory for :cd with fzf" })
