-- 方向ごとに独立したセッションを持たせ，同じキーで開閉トグルできるよう，
-- toggleterm の Terminal インスタンスを遅延生成して保持する
local edge_terminals = {}

--- Per-direction terminal definitions.
--- `wincmd` moves the window to the screen edge, and `dim`/`size` fix its width or height afterwards.
--- Both are applied in on_open because toggleterm ignores `size` on Terminal:new, has no left/top direction,
--- and splits the most recently opened terminal window when another one is already open.
--- `id` is a fixed high number and `hidden` is set so that `:ToggleTerm` (default target id 1)
--- and <C-t> never pick up or rewrite these terminals.
local edge_terminal_defs = {
    float = { id = 101, direction = 'float' },
    left = { id = 102, direction = 'vertical', wincmd = 'H', dim = 'width', size = 50 },
    bottom = { id = 103, direction = 'horizontal', wincmd = 'J', dim = 'height', size = 10 },
    top = { id = 104, direction = 'horizontal', wincmd = 'K', dim = 'height', size = 10 },
    right = { id = 105, direction = 'vertical', wincmd = 'L', dim = 'width', size = 50 },
}

--- Re-apply the fixed size of every open split terminal.
--- Moving a window to an edge redistributes the other windows, which would otherwise shrink or grow the terminals opened earlier.
local function apply_edge_sizes()
    for name, term in pairs(edge_terminals) do
        local def = edge_terminal_defs[name]
        if def.dim and term:is_open() then
            if def.dim == 'width' then
                vim.api.nvim_win_set_width(term.window, def.size)
            else
                vim.api.nvim_win_set_height(term.window, def.size)
            end
        end
    end
end

--- Toggle the terminal registered under `name`, creating it on first use.
--- Creation is deferred because `toggleterm.terminal` is only available after the plugin is lazy loaded.
---@param name string one of 'float', 'left', 'bottom', 'top', 'right'
local function toggle_edge_terminal(name)
    if not edge_terminals[name] then
        local Terminal = require('toggleterm.terminal').Terminal
        local def = edge_terminal_defs[name]
        edge_terminals[name] = Terminal:new({
            id = def.id,
            hidden = true,
            direction = def.direction,
            on_open = def.wincmd and function()
                vim.cmd('wincmd ' .. def.wincmd)
                apply_edge_sizes()
            end or nil,
        })
    end
    edge_terminals[name]:toggle()
end

--- Delete listed buffers through nvim-bufdel while keeping the ones pinned in bufferline.
--- nvim-bufdel's BufDelAll/BufDelOthers know nothing about bufferline pins, so buffers are
--- filtered here and passed one by one to keep its window-preserving deletion.
---@param keep_current boolean true to also keep the current buffer (like BufDelOthers)
local function delete_unpinned_buffers(keep_current)
    -- bufferline is loaded on VimEnter, but fall back to "nothing pinned" if it is unavailable
    local ok, groups = pcall(require, 'bufferline.groups')
    local current = vim.api.nvim_get_current_buf()
    local bufdel = require('bufdel')
    for _, bufinfo in ipairs(vim.fn.getbufinfo({ buflisted = 1 })) do
        local buf = bufinfo.bufnr
        local pinned = ok and groups._is_pinned({ id = buf })
        if not pinned and not (keep_current and buf == current) then
            bufdel.delete_buffer_expr(buf, false)
        end
    end
end

--- Open the snacks jumps picker with only the past (<C-o> side) or future (<C-i> side) entries.
--- Snacks.picker.jumps() always lists the whole jumplist and ignores the current position, so items are built here.
--- Entries are ordered nearest first and labelled with the count of <C-o>/<C-i> presses that reach them.
---@param past boolean true for the entries <C-o> goes back to, false for the ones <C-i> goes forward to
local function pick_jumps(past)
    local jumps, cur = unpack(vim.fn.getjumplist())
    -- cur is 0-based, so the entry the cursor is on (if any) is jumps[cur + 1]
    local from, to, step = cur, 1, -1
    if not past then
        from, to, step = cur + 2, #jumps, 1
    end
    local items = {}
    for i = from, to, step do
        local jump = jumps[i]
        local buf = jump.bufnr and vim.api.nvim_buf_is_valid(jump.bufnr) and jump.bufnr or nil
        local file = buf and vim.api.nvim_buf_get_name(buf) or jump.filename
        local line = buf and vim.api.nvim_buf_get_lines(buf, jump.lnum - 1, jump.lnum, false)[1] or nil
        table.insert(items, {
            label = tostring(math.abs(i - 1 - cur)),
            buf = buf,
            file = file,
            line = line,
            text = table.concat({ file or '', line or '' }, ' '),
            pos = jump.lnum > 0 and { jump.lnum, jump.col } or nil,
        })
    end
    Snacks.picker.jumps({ title = past and 'Jumps (past)' or 'Jumps (future)', finder = function() return items end })
end

return {
    -- 囲い文字操作
    { 'machakann/vim-sandwich', event = 'VeryLazy' },
    -- インデント自動調整
    {
        'timakro/vim-yadi',
        event = 'VeryLazy',
        config = function()
            -- Markdown は after/ftplugin/markdown.lua の 4 スペース設定を優先する
            if vim.bo.filetype ~= 'markdown' then
                vim.cmd('DetectIndent')
            end
        end
    },
    -- 括弧の自動補完
    {
        "windwp/nvim-autopairs",
        event = "InsertEnter",
        config = function()
            require("nvim-autopairs").setup({
                check_ts = true, -- Treesitter連携
                ts_config = {
                    lua = { "string" },
                    javascript = { "template_string" },
                },
                disable_filetype = {
                    "TelescopePrompt",
                    "vim",
                },
            })

            -- nvim-cmp連携
            local cmp_autopairs = require("nvim-autopairs.completion.cmp")
            local cmp = require("cmp")

            cmp.event:on(
                "confirm_done",
                cmp_autopairs.on_confirm_done()
            )
        end,
    },
    {
        "kylechui/nvim-surround",
        version = "*", -- 最新の安定版
        event = "VeryLazy",
        config = function()
            require("nvim-surround").setup({})
        end,
    },
    -- TODOコメント強調
    {
        'folke/todo-comments.nvim',
        event = { 'BufReadPre', 'BufNewFile' },
        dependencies = { 'nvim-lua/plenary.nvim' },
        opts = {
            -- 既定のキーワードに TASK/task を追加(既定分は deep merge で残る)
            keywords = { TASK = { icon = ' ', color = 'hint', alt = { 'task' } } },
        },
    },
    -- Highlights multiple words at once, each in a different color
    {
        't9md/vim-quickhl',
        keys = {
            { '<leader>h', '<Plug>(quickhl-manual-this)', mode = { 'n', 'x' }, desc = 'Toggle quickhl highlight' },
            { '<leader>H', '<Plug>(quickhl-manual-reset)', mode = { 'n', 'x' }, desc = 'Reset quickhl highlights' },
        },
    },
    -- スムーズスクロール
    {
        'karb94/neoscroll.nvim',
        event = 'VeryLazy',
        opts = {
            mappings = { '<C-u>', '<C-d>', '<C-b>', '<C-f>', '<C-y>', '<C-e>', 'zt', 'zz', 'zb' },
            duration_multiplier = 0.5,
        },
    },
    -- コメントアウト
    { 'numToStr/Comment.nvim', event = 'VeryLazy', opts = {} },
    -- Treesitter によるコードブロックの分割/結合
    {
        'Wansmer/treesj',
        dependencies = { 'nvim-treesitter/nvim-treesitter' },
        keys = {
            { '<leader>cj', function() require('treesj').toggle() end, desc = 'Toggle split/join (treesj)' },
        },
        cmd = { 'TSJToggle', 'TSJSplit', 'TSJJoin' },
        -- デフォルトの <leader>s* は検索系 prefix と衝突するため無効化し，必要なキーだけ keys で定義する
        opts = { use_default_keymaps = false, max_join_length = 150 },
    },
    -- Modern folding with treesitter/indent ranges and a preview of the folded lines
    {
        'kevinhwang91/nvim-ufo',
        event = { 'BufReadPost', 'BufNewFile' },
        dependencies = { 'kevinhwang91/promise-async' },
        keys = {
            -- zR/zM would change foldlevel and make ufo recompute every fold, so use ufo's versions instead
            { 'zR', function() require('ufo').openAllFolds() end, desc = 'Open all folds (ufo)' },
            { 'zM', function() require('ufo').closeAllFolds() end, desc = 'Close all folds (ufo)' },
            { 'zK', function() require('ufo').peekFoldedLinesUnderCursor() end, desc = 'Peek folded lines (ufo)' },
        },
        opts = {
            ---Use treesitter (with indent as fallback) rather than LSP,
            ---so folding works without adding foldingRange to the shared LSP capabilities.
            provider_selector = function()
                return { 'treesitter', 'indent' }
            end,
        },
        ---Sets up ufo, then paints the folded lines with the shared overlay bg only when the override is active (monokai-pro and enabled).
        ---monokai-pro applies its own UfoFoldedBg when `ufo` is first required, bypassing the user
        ---`override`, so the bg has to be reapplied afterwards (same as nvim-navic's WinBar in ui.lua).
        config = function(_, opts)
            require('ufo').setup(opts)
            require('config.colors').apply_code_bg()
        end,
    },
    -- 高機能な文字ジャンプ (f, F, t, T)．英字1文字はローマ字として日本語にもヒットさせる (migemo)
    {
        'smoka7/hop.nvim',
        event = 'VeryLazy',
        -- clever-f は migemo 辞書を借りるだけ．f/t のマッピングは hop 側で持つ
        dependencies = { { 'rhysd/clever-f.vim', init = function() vim.g.clever_f_not_overwrites_standard_mappings = 1 end } },
        config = function()
            local hop = require('hop')
            local directions = require('hop.hint').HintDirection
            local dict
            local function jump(direction, current_line_only)
                local ok, c = pcall(vim.fn.getcharstr)
                if not ok or c == '\27' then return end
                local pat = vim.fn.escape(c, '\\/.$^~[]')
                if c:match('^%l$') then
                    dict = dict or vim.fn['clever_f#migemo#utf8#load_dict']()
                    -- clever-f と同じく，辞書の単語マッチを先頭1文字に絞る
                    pat = dict[c] .. '\\&\\%(' .. c .. '\\|\\A\\)'
                end
                local before = vim.api.nvim_win_get_cursor(0)
                hop.hint_patterns({ direction = direction, current_line_only = current_line_only }, pat)
                -- hop は operator-pending で終端を 1 バイト右にずらすので，日本語だと文字の途中で切れる．文字末尾の次へ補正
                local row, col = unpack(vim.api.nvim_win_get_cursor(0))
                if vim.api.nvim_get_mode().mode == 'no' and direction == directions.AFTER_CURSOR and (row ~= before[1] or col ~= before[2]) then
                    local line = vim.api.nvim_get_current_line()
                    if col <= #line then vim.api.nvim_win_set_cursor(0, { row, col + vim.str_utf_end(line, col) }) end
                end
            end
            vim.keymap.set('', 'f', function() jump(directions.AFTER_CURSOR, true) end)
            vim.keymap.set('', 'F', function() jump(directions.BEFORE_CURSOR, true) end)
            vim.keymap.set('', 't', function() jump(directions.AFTER_CURSOR, false) end)
            vim.keymap.set('', 'T', function() jump(directions.BEFORE_CURSOR, false) end)
            hop.setup()
        end,
    },
    -- 行番号指定時のプレビュー
    { 'nacro90/numb.nvim', event = 'VeryLazy', opts = {} },
    -- 翻訳ツール
    {
        'uga-rosa/translate.nvim',
        opts = {
            -- head は元の行数に合わせて切るだけなので，元が1行の長文だとフロートが画面からはみ出す．
            -- window を後段に足してウィンドウ幅で折り返させる
            default = { parse_after = 'head,window' },
            -- 共有の翻訳 API (Google Apps Script) は数回に1回 10〜20 秒詰まり，curl はタイムアウト無しだと
            -- 返事が無いまま待ち続けることがある．打ち切って "Translate failed" を出させ，再実行できるようにする
            preset = { command = { google = { args = { '--max-time', '30' } } } },
        },
        keys = {
            {
                '<leader>r',
                function()
                    -- 空行は API が空文字を返し，幅0のフロートを開こうとして nvim_open_win がエラーになるため事前に弾く
                    if vim.api.nvim_get_current_line():match('^%s*$') then
                        vim.notify('Translate: current line is blank', vim.log.levels.INFO)
                        return
                    end
                    -- API の応答待ちが長いと押せていないように見えるため，受け付けたことを先に表示する
                    vim.notify('Translating...', vim.log.levels.INFO)
                    vim.cmd('Translate ja -output=floating')
                end,
                mode = 'n',
                desc = 'Translate',
            },
            {
                '<leader>r',
                function()
                    -- 先にビジュアルモードを抜けて '< '> を確定させ，範囲付きで呼ぶことで選択範囲を翻訳させる
                    vim.cmd('normal! \27')
                    vim.notify('Translating...', vim.log.levels.INFO)
                    vim.cmd("'<,'>Translate ja -output=floating")
                end,
                mode = 'v',
                desc = 'Translate',
            },
        },
    },
    -- ファイラ (NvimTree)
    {
        'nvim-tree/nvim-tree.lua',
        -- `nvim <dir>` のディレクトリバッファを起動時に乗っ取るため，キー押下を待たずに読み込む
        lazy = false,
        keys = {
            -- ツリー上なら閉じ，それ以外ならツリーを開いてフォーカスする (Toggle と Focus を統合)
            {
                "<leader>e",
                function()
                    if vim.bo.filetype == 'NvimTree' then
                        vim.cmd('NvimTreeClose')
                    else
                        vim.cmd('NvimTreeFocus')
                    end
                end,
                desc = "NvimTree Focus / Close",
            },
        },
        opts = {},
    },
    -- ウィンドウを維持してバッファ削除
    {
        'ojroques/nvim-bufdel',
        keys = {
            { "<leader>bd", "<cmd>BufDel<CR>", desc = "Close Current Buffer" },
            { "<leader>bP", function() delete_unpinned_buffers(false) end, desc = "Close All Unpinned Buffers" },
            { "<leader>bo", function() delete_unpinned_buffers(true) end, desc = "Close Other Unpinned Buffers" },
            { "<leader>bA", "<cmd>BufDelAll<CR>", desc = "Close All Buffers (including pinned)" },
            { "<leader>bO", "<cmd>BufDelOthers<CR>", desc = "Close Other Buffers (including pinned)" },
        },
        opts = { next = 'tabs', quit = false },
    },
    -- 組み込みターミナル改善
    {
        'akinsho/toggleterm.nvim',
        keys = {
            -- インサートモードでの <C-t> は Vim 標準のインデントキーであり，
            -- autolist.nvim の AutolistTab が内部でこれを発火してリストをインデントするため，
            -- ここに割り当てると markdown でリスト行を Tab したときにターミナルが開いてしまう
            { '<C-t>', '<CMD>ToggleTerm direction=float<CR>', mode = {'n', 'v'}, desc = 'ToggleTerm open float' },
            -- 旧 <leader>t を残すと <leader>t* の prefix になり timeoutlen 待ちの遅延が出るため削除した
            { '<leader>tt', function() toggle_edge_terminal('float') end, mode = {'n', 'v'}, desc = 'Toggle terminal (float)' },
            { '<leader>th', function() toggle_edge_terminal('left') end, mode = {'n', 'v'}, desc = 'Toggle terminal (left)' },
            { '<leader>tj', function() toggle_edge_terminal('bottom') end, mode = {'n', 'v'}, desc = 'Toggle terminal (bottom)' },
            { '<leader>tk', function() toggle_edge_terminal('top') end, mode = {'n', 'v'}, desc = 'Toggle terminal (top)' },
            { '<leader>tl', function() toggle_edge_terminal('right') end, mode = {'n', 'v'}, desc = 'Toggle terminal (right)' },
        },
        config = function()
            require('toggleterm').setup()
            vim.api.nvim_create_autocmd('TermOpen', {
                pattern = { 'term://*' },
                callback = function()
                    vim.keymap.set('t', '<ESC>', [[<C-\><C-n>]], { buffer = 0, silent = true, desc = 'Exit terminal mode' })
                end
            })
        end
    },
    -- 各種汎用ユーティリティ (Snacks)
    {
        "folke/snacks.nvim",
        lazy = false,
        opts = {
            bigfile = { enabled = true },
            dashboard = { enabled = true },
            explorer = { enabled = false },
            -- Disabled to avoid double rendering with hlchunk.nvim, which now draws indent guides.
            indent = { enabled = false },
            input = { enabled = true },
            picker = { enabled = true },
            notifier = { enabled = true },
            -- Off: to draw the file early it starts treesitter synchronously, and compiling the highlight
            -- query then blocks startup (~250ms for typescript); plugins/treesitter.lua defers it instead
            quickfile = { enabled = false },
            scope = { enabled = true },
            scroll = { enabled = false },
            statuscolumn = { enabled = true },
            words = { enabled = true },
            styles = { scratch = { width = 200, height = 50 } }
        },
        ---Sets up snacks, then paints the picker with the black code bg only when the override is active (monokai-pro and enabled).
        ---background_clear does not cover snacks, and monokai-pro applies its sideBar-colored picker groups
        ---when `snacks` is first required, bypassing the user `override` (same as UfoFoldedBg above).
        ---Only bg is replaced so the theme's fg (title and prompt colors) is kept.
        config = function(_, opts)
            require('snacks').setup(opts)
            require('config.colors').apply_code_bg()
        end,
        keys = {
            { "<leader>.",  function() Snacks.scratch() end, desc = "Toggle Scratch Buffer" },
            { "<leader>S",  function() Snacks.scratch.select() end, desc = "Select Scratch Buffer" },
            { "<leader>,",  function() Snacks.picker.buffers() end, desc = "Buffers" },
            { "<leader>fb", function() Snacks.picker.buffers() end, desc = "Buffers" },
            { "<leader>n",  function() Snacks.notifier.show_history() end, desc = "Notification History" },
            { "<leader>sj", function() pick_jumps(true) end, desc = "Jumps (past)" },
            { "<leader>sJ", function() pick_jumps(false) end, desc = "Jumps (future)" },
            { "<leader>un", function() Snacks.notifier.hide() end, desc = "Dismiss All Notifications" },
        },
        init = function()
            vim.api.nvim_create_autocmd("User", {
                pattern = "VeryLazy",
                callback = function()
                    _G.dd = function(...) Snacks.debug.inspect(...) end
                    _G.bt = function() Snacks.debug.backtrace() end

                    if vim.fn.has("nvim-0.11") == 1 then
                        vim.print = function(_, ...) dd(...) end
                    else
                        vim.print = _G.dd
                    end

                    Snacks.toggle.diagnostics():map("<leader>ud")
                    Snacks.toggle.inlay_hints():map("<leader>uh")
                    Snacks.toggle.new({
                        name = "Textlint",
                        get = function() return vim.g.textlint ~= false end,
                        set = function(state)
                            vim.g.textlint = state
                            local lint = require("lint")
                            if state then
                                -- No linter name: only filetypes in linters_by_ft (markdown/tex) are linted
                                if vim.fn.executable("textlint") == 1 then lint.try_lint() end
                            else
                                vim.diagnostic.reset(lint.get_namespace("textlint"))
                            end
                        end,
                    }):map("<leader>ul")
                end,
            })
        end,
    },
    -- ヤンク履歴管理
    {
        "gbprod/yanky.nvim",
        dependencies = { "folke/snacks.nvim" },
        opts = {
            ring = {
                history_length = 100,
                storage = "shada",
                storage_path = vim.fn.stdpath("data") .. "/databases/yanky.db",
                sync_with_numbered_registers = true,
                cancel_event = "update",
                ignore_registers = { "_" },
                update_register_on_cycle = false,
            },
            system_clipboard = { sync_with_ring = true },
        },
        keys = {
            { "y", "<Plug>(YankyYank)", mode = { "n", "x" } },
            { "p", "<Plug>(YankyPutAfter)", mode = { "n", "x" } },
            { "P", "<Plug>(YankyPutBefore)", mode = { "n", "x" } },
            { "gp", "<Plug>(YankyGPutAfter)", mode = { "n", "x" } },
            { "gP", "<Plug>(YankyGPutBefore)", mode = { "n", "x" } },
            { "=p", "<Plug>(YankyPutAfterFilter)" },
            { "=P", "<Plug>(YankyPutBeforeFilter)" },
            -- Normal mode only, so these do not clash with the nvim-cmp insert-mode <C-n>/<C-p>
            { "<C-p>", "<Plug>(YankyPreviousEntry)", desc = "Cycle to previous yank entry" },
            { "<C-n>", "<Plug>(YankyNextEntry)", desc = "Cycle to next yank entry" },
            { "<leader>ph", function() Snacks.picker.yanky() end, mode = { "n", "x" }, desc = "Open Yank History" },
            { "<leader>pc", '"+<Plug>(YankyPutAfter)', mode = { "n", "x" }, remap = true, desc = "Paste clipboard after" },
            { "<leader>Pc", '"+<Plug>(YankyPutBefore)', mode = { "n", "x" }, remap = true, desc = "Paste clipboard before" },
        },
    },
    -- ファジーファインダー (Telescope)
    {
        'nvim-telescope/telescope.nvim',
        cmd = 'Telescope',
        dependencies = { 'nvim-lua/plenary.nvim' },
        keys = {
            { '<leader><space>', '<CMD>Telescope find_files<CR>', desc = 'Telescope find files'},
            { '<leader>ff', '<CMD>Telescope find_files<CR>', desc = 'Telescope find files'},
            { '<leader>/', '<CMD>Telescope live_grep<CR>', desc = 'Telescope live grep'},
            { '<leader>sg', '<CMD>Telescope live_grep<CR>', desc = 'Telescope live grep'},
        },
        config = function()
            require('telescope').setup({
                defaults = {
                    -- 検索結果のノイズを減らすため，除外したいファイル・フォルダを指定する
                    file_ignore_patterns = {
                        "%.meta$",       -- Unityの.metaファイルを完全に除外
                        "%.asset$",      -- .assetファイルを除外（必要なら）
                        "%.unity$",      -- シーンファイルを除外（コードだけに集中したい場合）
                        "%.prefab$",	 -- prefabファイルの除外
                        "^Library/",     -- Unityの内部キャッシュフォルダを除外
                        "^Temp/",        -- 一時フォルダを除外
                        "^Logs/",        -- ログフォルダを除外
                        "^obj/",         -- .NETのビルド生成フォルダを除外
                        "%.user$",       -- 個人設定ファイルを除外
                        "%.DS_Store$",   -- Macのシステムファイルを除外
                    },

                    -- パスの表示方法（ファイル名を見やすくする設定。お好みで）
                    path_display = { "truncate" },
                },
            })
        end,
    }
}
