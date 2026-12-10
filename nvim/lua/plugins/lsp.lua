-- ====================================================================
-- LSP共通キーマップ定義
-- ====================================================================
---Set the buffer-local LSP keymaps.
---Takes only bufnr because the client is not needed to define the mappings.
---@param bufnr integer
local lsp_keybindings = function(bufnr)
    ---Set a normal-mode buffer-local keymap.
    ---Exists to avoid repeating the shared buffer/silent options across the mappings below.
    ---@param lhs string
    ---@param rhs string|function
    ---@param desc string
    local function map(lhs, rhs, desc)
        vim.keymap.set('n', lhs, rhs, { buffer = bufnr, silent = true, desc = desc })
    end
    map('gd', '<cmd>Lspsaga goto_definition<CR>', 'LSP Go to Definition')
    map('gr', '<cmd>Lspsaga finder<CR>', 'LSP Finder')
    map('gn', '<cmd>Lspsaga rename<CR>', 'LSP Rename')
    map('gca', '<cmd>Lspsaga code_action<CR>', 'LSP Code Action')
    map('gh', '<cmd>Lspsaga hover_doc<CR>', 'LSP Hover Doc')
    map('gp', '<cmd>Lspsaga peek_definition<CR>', 'LSP Peek Definition')
    map('gf', function() vim.lsp.buf.format({ bufnr = bufnr }) end, 'Format buffer')
end

return {
    -- LSP UI改善
    {
        'nvimdev/lspsaga.nvim',
        dependencies = { 'nvim-treesitter/nvim-treesitter', 'nvim-tree/nvim-web-devicons' },
        event = 'LspAttach',
        opts = {
            ui = { code_action = '' },
            lightbulb = { virtual_text = false },
            -- Breadcrumbs are shown by nvim-navic in the lualine winbar instead
            symbol_in_winbar = { enable = false },
        },
        ---Sets up lspsaga and closes the code action preview together with its action list.
        ---lspsaga closes the preview only from its own keys (`q`, `<CR>`, number shortcuts),
        ---so leaving the list any other way (`:q`, `<leader>wd`, window moves) orphans the
        ---preview, which is unfocusable and therefore cannot be closed by hand.
        ---@param opts table
        config = function(_, opts)
            require('lspsaga').setup(opts)

            vim.api.nvim_create_autocmd('WinLeave', {
                group = vim.api.nvim_create_augroup('lspsaga-codeaction-preview', {}),
                callback = function()
                    -- Avoid loading the module just to check; no list can exist before it is loaded
                    local codeaction = package.loaded['lspsaga.codeaction']
                    if not codeaction or vim.api.nvim_get_current_win() ~= codeaction.action_winid then
                        return
                    end
                    -- Windows cannot be closed while WinLeave is still being processed
                    vim.schedule(function() codeaction:close_action_window() end)
                end,
            })

            -- Patch the metatable rather than the module table: the module table is lspsaga's
            -- ctx, whose keys are all wiped by clean_ctx() after every applied action.
            local action_list = getmetatable(require('lspsaga.codeaction'))
            local action_callback = action_list.action_callback
            ---Opens the action list, then restores linewise j/k inside it.
            ---The global j/k -> gj/gk mapping lands on the second screen row of a wrapped item,
            ---and lspsaga's CursorMoved handler snaps the cursor back to column 1 of the same
            ---item, so the cursor could never leave a wrapped item.
            ---@param self table
            action_list.action_callback = function(self, ...)
                action_callback(self, ...)
                if self.action_bufnr and vim.api.nvim_buf_is_valid(self.action_bufnr) then
                    for _, key in ipairs({ 'j', 'k' }) do
                        vim.keymap.set('n', key, key, { buffer = self.action_bufnr, nowait = true })
                    end
                end
            end
        end,
    },
    -- 診断一覧 (Trouble)
    -- Mapped via lazy `keys` instead of LspAttach so the list also opens for
    -- diagnostics from non-LSP sources and before any server has attached.
    {
        'folke/trouble.nvim',
        dependencies = { 'nvim-tree/nvim-web-devicons' },
        cmd = 'Trouble',
        keys = {
            { 'gl', '<cmd>Trouble diagnostics toggle<CR>', desc = 'Diagnostics list (Trouble)' },
        },
        opts = {
            -- Move the cursor into the list on open so it can be navigated right away
            focus = true,
        },
    },
    -- 文章校正 (textlint)．ルールは ~/.textlintrc.json か各プロジェクトの .textlintrc で決める
    {
        'mfussenegger/nvim-lint',
        -- Only lints on save. Loading on ft made lazy.nvim fire FileType again, re-sourcing vimtex's
        -- syntax (~15ms) when a .tex file is opened; lazy.nvim replays this event into the autocmd below
        event = { 'BufWritePost *.md', 'BufWritePost *.tex' },
        config = function()
            local lint = require('lint')
            -- nvim-lint ships no textlint definition
            lint.linters.textlint = {
                cmd = 'textlint',
                stdin = true,
                args = {
                    -- textlint only looks for a config in its cwd, so pass the nearest project one or fall back to ~/.textlintrc.json
                    '--config', function()
                        return vim.fs.find(function(name) return name:match('^%.textlintrc') ~= nil end,
                                { upward = true, path = vim.fs.dirname(vim.api.nvim_buf_get_name(0)) })[1]
                            or vim.fn.expand('~/.textlintrc.json')
                    end,
                    '--format', 'json', '--stdin', '--stdin-filename', function() return vim.api.nvim_buf_get_name(0) end,
                },
                ignore_exitcode = true, -- exits 1 whenever it finds a problem
                parser = function(output, bufnr)
                    local ok, results = pcall(vim.json.decode, output)
                    if not ok or not results[1] then return {} end
                    -- textlint columns count UTF-16 units; diagnostics need byte offsets or Japanese text is misplaced
                    local function byte_col(pos)
                        local line = vim.api.nvim_buf_get_lines(bufnr, pos.line - 1, pos.line, false)[1] or ''
                        local ok_idx, idx = pcall(vim.str_byteindex, line, 'utf-16', pos.column - 1, false)
                        return ok_idx and idx or 0
                    end
                    return vim.tbl_map(function(m)
                        local s, e = m.loc.start, m.loc['end']
                        return {
                            lnum = s.line - 1, col = byte_col(s),
                            end_lnum = e.line - 1, end_col = byte_col(e),
                            message = m.message, code = m.ruleId, source = 'textlint',
                            severity = m.severity == 2 and vim.diagnostic.severity.ERROR or vim.diagnostic.severity.WARN,
                        }
                    end, results[1].messages)
                end,
            }
            lint.linters_by_ft = { markdown = { 'textlint' }, tex = { 'textlint' } }
            vim.api.nvim_create_autocmd('BufWritePost', {
                group = vim.api.nvim_create_augroup('textlint-on-save', {}),
                pattern = { '*.md', '*.tex' },
                callback = function()
                    -- Without this guard every save would error on machines where textlint is not installed yet
                    -- vim.g.textlint is flipped by <leader>ul (plugins/edit.lua)
                    if vim.g.textlint ~= false and vim.fn.executable('textlint') == 1 then lint.try_lint() end
                end,
            })
        end,
    },
    -- LSP インストーラ (Mason)
    {
        'mason-org/mason.nvim',
        cmd = { 'Mason', 'MasonInstall', 'MasonUninstall', 'MasonUpdate', 'MasonLog' },
        opts = {
            ui = { border = 'single' },
            -- roslyn は公式 registry に無いため，Crashdummyy の registry を追加して Mason から見つけられるようにする
            registries = {
                "github:mason-org/mason-registry",
                "github:Crashdummyy/mason-registry",
            }
        }
    },
    {
        'mason-org/mason-lspconfig.nvim',
        dependencies = { 'mason-org/mason.nvim', 'neovim/nvim-lspconfig' },
        -- Reading the Mason registry for ensure_installed / automatic_enable costs ~20ms, so it is kept
        -- off the startup path; vim.lsp.enable() still attaches to the buffers that are already open
        event = 'VeryLazy',
        opts = {
            -- Install these automatically so a fresh environment gets TS/JS, Go, Ruby, Python, Shell, LaTeX, HTML, CSS and JSON support
            ensure_installed = { "ts_ls", "gopls", "ruby_lsp", "pyright", "bashls", "texlab", "html", "cssls", "jsonls" },
            automatic_enable = { exclude = { "rust_analyzer" } },
        },
    },
    -- LSP 本体設定
    {
        'neovim/nvim-lspconfig',
        lazy = false, -- 起動時から :LspInfo などを有効にする
        config = function()
            vim.lsp.config('*', { capabilities = require('cmp_nvim_lsp').default_capabilities() })

            ---Inlay hint settings for ts_ls.
            ---ts_ls returns no inlay hints unless they are explicitly enabled on the
            ---server side, so the global vim.lsp.inlay_hint.enable() alone is not enough.
            ---"literals" is used for parameter names to avoid excessive noise.
            local ts_inlay_hints = {
                includeInlayParameterNameHints = 'literals',
                includeInlayParameterNameHintsWhenArgumentMatchesName = false,
                includeInlayFunctionParameterTypeHints = true,
                includeInlayVariableTypeHints = true,
                includeInlayVariableTypeHintsWhenTypeMatchesName = false,
                includeInlayPropertyDeclarationTypeHints = true,
                includeInlayFunctionLikeReturnTypeHints = true,
                includeInlayEnumMemberValueHints = true,
            }
            vim.lsp.config('ts_ls', {
                settings = {
                    typescript = { inlayHints = ts_inlay_hints },
                    javascript = { inlayHints = ts_inlay_hints },
                },
            })

            ---Show inlay hints only while <C-A-i> is held.
            ---Terminals never report modifier-only presses, so holding Ctrl+Alt alone
            ---is undetectable. Instead we rely on key auto-repeat: each repeat restarts
            ---a timer, and once repeats stop (key released) the timer hides the hints.
            ---Two timeouts are used: the first press must outlast the OS initial repeat
            ---delay (500ms) to avoid flicker, but once repeats flow (every 30ms) a short
            ---timeout suffices, which makes the hints disappear quickly on release.
            local hold_first_ms = 600
            local hold_repeat_ms = 100
            local hold_timer = assert(vim.uv.new_timer())
            -- Remember whether hints were already on (e.g. via <leader>uh) so releasing
            -- the key does not turn off a persistent toggle.
            local enabled_before_hold = nil
            vim.keymap.set({ 'n', 'i', 'x' }, '<C-A-i>', function()
                -- nil means this is the first press of a hold, not an auto-repeat
                local is_first_press = enabled_before_hold == nil
                if is_first_press then
                    enabled_before_hold = vim.lsp.inlay_hint.is_enabled()
                    vim.lsp.inlay_hint.enable(true)
                end
                hold_timer:stop()
                local timeout = is_first_press and hold_first_ms or hold_repeat_ms
                hold_timer:start(timeout, 0, vim.schedule_wrap(function()
                    if not enabled_before_hold then
                        vim.lsp.inlay_hint.enable(false)
                    end
                    enabled_before_hold = nil
                end))
            end, { silent = true, desc = 'Show inlay hints while held' })

            vim.api.nvim_create_user_command('InlayHintToggle', function()
                vim.lsp.inlay_hint.enable(not vim.lsp.inlay_hint.is_enabled())
                print(string.format("Inlay Hint: %s", vim.lsp.inlay_hint.is_enabled()))
            end, {})

            ---Initial state of the diagnostic float and format-on-save toggles, plus the
            ---command that flips the latter.
            ---LspAttach fires for every client on every buffer, so initializing these inside
            ---it would reset a user's toggle to true whenever another buffer attaches a server.
            ---They are global, so they are set up once here at startup instead.
            vim.g.show_diagnostics = true
            vim.g.autoformat = true
            vim.api.nvim_create_user_command('AutoFormatToggle', function()
                vim.g.autoformat = not vim.g.autoformat
                print(string.format("Auto Format: %s", vim.g.autoformat))
            end, {})

            vim.api.nvim_create_autocmd('LspAttach', {
                group = vim.api.nvim_create_augroup('LspAttachSettings', {}),
                callback = function(args)
                    local client = assert(vim.lsp.get_client_by_id(args.data.client_id))
                    local bufnr = args.buf
                    lsp_keybindings(bufnr)

                    vim.diagnostic.config({ virtual_text = false })


                    vim.keymap.set('n', '<leader>xX', '<cmd>Lspsaga show_workspace_diagnostics<CR>', {
                        buffer = bufnr, silent = true, desc = 'LSP Workspace Diagnostics',
                    })
                    vim.keymap.set('n', 'ge', '<cmd>Lspsaga show_cursor_diagnostics<CR>', {
                        buffer = bufnr, silent = true, desc = 'LSP Cursor Diagnostics',
                    })

                    -- virtual_text is off, so pop up the diagnostic under the cursor instead.
                    -- Cleared per buffer because LspAttach fires once for each attached client.
                    local hover_group = vim.api.nvim_create_augroup('DiagnosticHoverFloat', { clear = false })
                    vim.api.nvim_clear_autocmds({ group = hover_group, buffer = bufnr })
                    vim.api.nvim_create_autocmd('CursorHold', {
                        group = hover_group,
                        buffer = bufnr,
                        callback = function()
                            if vim.g.show_diagnostics then
                                vim.diagnostic.open_float({ scope = 'cursor', focus = false })
                            end
                        end,
                    })

                    vim.keymap.set('n', '<leader>uD', function()
                        vim.g.show_diagnostics = not vim.g.show_diagnostics
                        print(string.format("Show Diagnostic: %s", vim.g.show_diagnostics))
                    end, { buffer = bufnr, silent = true, desc = 'Change Diagnostic View' })

                    if not client:supports_method('textDocument/willSaveWaitUntil') and client:supports_method('textDocument/formatting') then
                        vim.api.nvim_create_autocmd('BufWritePre', {
                            group = vim.api.nvim_create_augroup('LspAutoFormat', { clear = false }),
                            buffer = bufnr,
                            callback = function()
                                if vim.g.autoformat then
                                    vim.lsp.buf.format({ bufnr = bufnr, id = client.id, timeout_ms = 1000 })
                                end
                            end,
                        })
                    end
                end,
            })
        end
    },
    -- Roslyn 関連プラグイン
    {
        "khoido2003/roslyn-filewatch.nvim",
        lazy = true,
    },
    {
        "seblyng/roslyn.nvim",
        ft = { "cs" },
        -- mason is no longer loaded at startup, and the roslyn server is found on mason's bin dir
        dependencies = { 'mason-org/mason.nvim' },
        config = function()
            -- 1. ファイル同期プラグイン（filewatch）のセットアップ
            local ok, filewatch = pcall(require, "roslyn-filewatch")
            if ok then
                filewatch.setup({
                    preset = "unity",
                })
            end

            -- 2. roslyn のセットアップ
            require("roslyn").setup({
                choose_target = function(targets)
                    for _, target in ipairs(targets) do
                        -- ".Player.sln" や ".slnx" という名前が含まれていない、
                        -- メインの ".sln" ファイルを見つけたらそれを自動で返す
                        if not target:match("%.Player%.sln$") and not target:match("%.slnx$") then
                            return target
                        end
                    end
                    -- 見つからなかった場合の保険として最初のものを返す
                    return targets[1]
                end,
            })
        end,
    },
    -- 進捗表示
    { 'j-hui/fidget.nvim', event = 'LspAttach', opts = {} },
    -- Lua 開発支援 (lazydev)
    {
        "folke/lazydev.nvim",
        ft = "lua",
        opts = { library = { { path = "${3rd}/luv/library", words = { "vim%.uv" } } } },
    },
}
