local colors = require('config.colors')

return {
-- カラースキーム (Monokai Pro)
    {
        "loctvl842/monokai-pro.nvim",
        lazy = false,
        priority = 1000,
        config = function()
            require("monokai-pro").setup({
                filter = "pro",
                styles = {
                    comment = { italic = true },
                    keyword = { italic = true },
                },
                -- Plugins listed here use editor.background instead of their own panel colors.
                -- The defaults are kept and nvim-tree / which-key are added so they share the black code bg
                -- (which-key otherwise uses the gray suggest-widget bg for its popup)
                background_clear = { "toggleterm", "telescope", "renamer", "notify", "nvim-tree", "which-key" },
                -- bufferline is themable, so monokai-pro's BufferLine*Selected groups (including devicons)
                -- take precedence; they all derive from tab.activeBackground, so match it to the code bg here.
                -- editor.background is also overridden because plugin highlights (Telescope, FloatBorder, ...)
                -- are built from it directly, so overriding only Normal would leave them on the theme's gray bg.
                -- Non-selected tabs (inactive, and visible in another window) and the bufferline fill
                -- (editorGroupHeader.tabsBackground) share colors.tab_bg, the gray the other dark themes use,
                -- so that they blend into the empty area and only the selected tab stands out
                -- colors.enabled is checked instead of is_active() because vim.g.colors_name
                -- still holds the previous colorscheme while monokai-pro is being loaded
                override_scheme = function(scheme)
                    if not colors.enabled then
                        return {}
                    end
                    return {
                        editor = { background = colors.code_bg },
                        editorGroupHeader = { tabsBackground = colors.tab_bg },
                        tab = {
                            activeBackground = colors.code_bg,
                            inactiveBackground = colors.tab_bg,
                            unfocusedActiveBackground = colors.tab_bg,
                        },
                    }
                end,
                override = function(c)
                    local groups = {}
                    if colors.enabled then
                        -- overlay_bg is tuned against the black code area, so it is only used together with it;
                        -- with the black bg disabled these groups keep the theme's own colors
                        -- treesitter-context links to NormalFloat by default, whose gray bg stands out too much against the black code area
                        groups.TreesitterContext = { bg = colors.overlay_bg }
                        -- Folded lines share the treesitter-context bg so both "collapsed/pinned" areas look alike
                        -- (UfoFoldedBg is reapplied by colors.apply_code_bg(), see config/colors.lua)
                        groups.Folded = { bg = colors.overlay_bg }
                        local black = { bg = colors.code_bg }
                        groups.Normal = black
                        -- Inactive windows use NormalNC, which otherwise keeps the theme's gray bg;
                        -- tint.nvim already marks unfocused windows, so the bg stays identical to Normal
                        groups.NormalNC = black
                        -- navic icons define only fg and inherit WinBar's bg, so keep it equal to Normal
                        groups.WinBar = black
                        groups.WinBarNC = black
                        -- The theme paints floats with the gray suggest-widget bg, and Lspsaga (hover, code action,
                        -- diagnostics), vim.diagnostic floats and avante's prompt input all link to NormalFloat;
                        -- FloatBorder already uses editor.background, so only the body needs to match it
                        groups.NormalFloat = black
                    end
                    return groups
                end,
            })
            -- The colorscheme is applied by init.lua (the last one used, or monokai-pro), not here
        end
    },
    -- Colorscheme (Tokyo Night), loaded at startup so that its variants appear in :colorscheme completion.
    -- setup() only stores the options without applying the theme, so the one applied by init.lua stays the initial colorscheme
    {
        'folke/tokyonight.nvim',
        lazy = false,
        priority = 1000,
        opts = {
            ---Replaces the dark backgrounds with the shared black code bg.
            ---colors.enabled is checked instead of is_active() because vim.g.colors_name still holds
            ---the previous colorscheme while tokyonight is being loaded. The light variant (tokyonight-day)
            ---is excluded through 'background', which tokyonight sets from the variant before calling this.
            ---Everything derived from these keys (Normal, floats, sidebars, statusline) follows automatically.
            ---@param c table tokyonight palette
            on_colors = function(c)
                if not colors.enabled or vim.o.background ~= 'dark' then
                    return
                end
                c.bg = colors.code_bg
                c.bg_dark = colors.code_bg
                c.bg_float = colors.code_bg
                c.bg_sidebar = colors.code_bg
                c.bg_popup = colors.code_bg
                c.bg_statusline = colors.code_bg
            end,
            ---Gives folded lines and the pinned treesitter-context the overlay bg, as monokai-pro does.
            ---The same guard as on_colors applies, so the theme keeps its own colors in tokyonight-day and while disabled.
            ---@param hl table highlight groups of the theme
            on_highlights = function(hl)
                if not colors.enabled or vim.o.background ~= 'dark' then
                    return
                end
                hl.Folded = vim.tbl_extend('force', hl.Folded or {}, { bg = colors.overlay_bg })
                hl.TreesitterContext = { bg = colors.overlay_bg }
            end,
        },
    },
    -- Colorscheme (Iceberg), loaded at startup so that it appears in :colorscheme completion
    {
        'cocopon/iceberg.vim',
        lazy = false,
        priority = 1000,
    },
    -- Colorscheme (GitHub), loaded at startup so that its variants (github_dark, github_light, ...)
    -- appear in :colorscheme completion
    {
        'projekt0n/github-nvim-theme',
        name = 'github-theme',
        lazy = false,
        priority = 1000,
        opts = {
            -- Markdown link text links to Special, which the theme paints with the plain fg (white)
            groups = { all = { ['@markup.link.label'] = { fg = 'palette.blue' } } },
        },
    },
    -- ステータスライン
    {
        'nvim-lualine/lualine.nvim',
        lazy = false,
        dependencies = { 'nvim-tree/nvim-web-devicons', 'SmiteshP/nvim-navic' },
        config = function()
            local navic = require('nvim-navic')
            local my_sections = {
                -- Rounded outer caps give the bubbles look from lualine's examples/bubbles.lua
                lualine_a = { { 'filename', separator = { left = '' }, right_padding = 2 } },
                lualine_b = { 'branch', 'diff', 'diagnostics' },
                lualine_c = { { 'filename', file_status = false, path = 3 }, 'selectioncount' },
                lualine_x = { { require('lazy.status').updates, cond = require('lazy.status').has_updates } },
                lualine_y = { 'encoding', 'fileformat', 'filetype' },
                lualine_z = { { '%l/%L:%c (%p%%)', separator = { right = '' }, left_padding = 2 } }
            }
            ---Winbar showing the nvim-navic breadcrumbs of the cursor position.
            ---The component is hidden while no LSP with documentSymbol is attached.
            local my_winbar = {
                lualine_c = { { function() return navic.get_location() end, cond = navic.is_available } },
            }
            ---Winbar of unfocused windows showing only the file name.
            ---The focused window already shows its file in the statusline, so the name is needed only
            ---where the statusline cannot tell which file a split is displaying.
            local my_inactive_winbar = {
                lualine_c = {
                    {
                        'filename',
                        -- Limited to file buffers so panels like NvimTree or terminals do not show
                        -- their internal buffer names (e.g. "NvimTree_1 [-]")
                        cond = function() return vim.bo.buftype == '' end,
                    },
                },
            }
            ---Builds the lualine theme for the current colorscheme.
            ---monokai-pro keeps its explicit theme (with the middle sections sharing the editor background
            ---while the black bg is active, so the winbar drawn with section c blends into the code area).
            ---Other colorschemes use 'auto', which loads the theme bundled with the colorscheme
            ---(tokyonight ships one per variant and already reads its black palette) or derives one from highlights.
            ---@return table|string
            local function build_theme()
                if vim.g.colors_name ~= 'monokai-pro' then
                    return 'auto'
                end
                local theme = vim.deepcopy(require('lualine.themes.monokai-pro'))
                if colors.is_active() then
                    theme.normal.c.bg = colors.code_bg
                    theme.normal.x.bg = colors.code_bg
                end
                return theme
            end
            ---(Re)applies the lualine config with a theme built for the current colorscheme and black bg state.
            local function setup_lualine()
                require('lualine').setup({
                    options = {
                        theme = build_theme(),
                        component_separators = '',
                        section_separators = { left = '', right = '' },
                    },
                    sections = my_sections,
                    winbar = my_winbar,
                    inactive_winbar = my_inactive_winbar,
                })
            end
            -- The theme depends on the colorscheme and on :BlackBgToggle (which reloads the colorscheme),
            -- so lualine is set up whenever the colorscheme is loaded. No setup here: init.lua always
            -- applies a colorscheme after lazy.nvim, which would only repeat it
            vim.api.nvim_create_autocmd('ColorScheme', {
                group = vim.api.nvim_create_augroup('LualineBlackBg', { clear = true }),
                callback = setup_lualine,
            })
        end
    },
    -- Breadcrumbs of the current code context, provided by LSP document symbols
    {
        'SmiteshP/nvim-navic',
        dependencies = { 'neovim/nvim-lspconfig' },
        lazy = true,
        opts = {
            -- Attach automatically on LspAttach, so no on_attach wiring is needed in lsp.lua
            lsp = { auto_attach = true },
            highlight = true,
        },
        ---Sets up navic, then repaints WinBar to match the code background.
        ---monokai-pro applies its navic highlights (including WinBar) when nvim-navic is first
        ---required, bypassing the user `override`, so the bg has to be reapplied afterwards.
        config = function(_, opts)
            require('nvim-navic').setup(opts)
            colors.apply_code_bg()
        end,
    },
    -- バッファライン
    {
        'akinsho/bufferline.nvim',
        version = '*',
        event = 'VimEnter',
        dependencies = { 'nvim-tree/nvim-web-devicons' },
        keys = {
            { '<leader>bp', '<CMD>BufferLineTogglePin<CR>', desc = 'Toggle Pin Buffer' },
        },
        opts = {
            options = {
                -- Slanted tab edges, as shown in the bufferline.nvim README
                separator_style = 'slant',
                -- Show the bufferline only when two or more buffers are open
                always_show_bufferline = false,
                diagnostics = 'nvim_lsp',
                -- The terminal cannot shrink a single glyph, so a visually smaller one replaces the default 󰅖
                buffer_close_icon = '×',
                -- Reveal the close icon only while hovering, so idle tabs stay uncluttered.
                -- Requires 'mousemoveevent' (set in config/base.lua)
                hover = {
                    enabled = true,
                    delay = 200,
                    reveal = { 'close' },
                },
            },
            ---Bufferline derives its tab colors by darkening Normal's bg, which is pure black under the themes
            ---given the black code bg, so every tab ended up as black as the selected one.
            ---Non-selected tabs and the fill are moved onto colors.tab_bg so the selected tab stands out.
            ---monokai-pro sets these groups itself, which bufferline does not override, so it gets the gray
            ---through its override_scheme instead.
            ---Called again on every colorscheme load, so themes without the black bg keep bufferline's own colors.
            ---@param defaults table
            highlights = function(defaults)
                local colors = require('config.colors')
                if not colors.is_active() then
                    return {}
                end
                local gray = colors.tab_bg
                local overrides = {}
                for name, hl in pairs(defaults.highlights) do
                    local new = {}
                    if not name:match('selected') and hl.bg and hl.bg:lower() == colors.code_bg then
                        new.bg = gray
                    end
                    -- The slanted edges are drawn with the separator fg, which must match the fill
                    if name:match('separator') and hl.fg and hl.fg:lower() == colors.code_bg then
                        new.fg = gray
                    end
                    if next(new) then
                        overrides[name] = new
                    end
                end
                return overrides
            end,
        },
    },
    -- カラーコード着色
    {
        'norcalli/nvim-colorizer.lua',
        event = { 'BufReadPre', 'BufNewFile' },
        config = function() require('colorizer').setup() end
    },
    -- Highlights the current chunk and draws indent guides.
    -- Replaces snacks.nvim indent so that guides are rendered by a single plugin.
    {
        'shellRaining/hlchunk.nvim',
        event = { 'BufReadPre', 'BufNewFile' },
        opts = {
            chunk = {
                enable = true,
                -- The second entry is used for invalid chunks, so it stays red to keep errors noticeable.
                style = {
                    { fg = '#FFFFFF' },
                    { fg = '#C21F30' },
                },
            },
            indent = {
                enable = true,
                -- Cycled per indent level (red, yellow, green, cyan, blue, violet, orange).
                -- Dark tones are used so the guides stay in the background and don't distract from the code.
                style = {
                    '#70363A',
                    '#72603D',
                    '#4C613C',
                    '#2B5B61',
                    '#305777',
                    '#633C6E',
                    '#684D33',
                },
            },
        },
    },
    -- Whitespace強調
    {
        'ntpeters/vim-better-whitespace',
        -- 保存時の削除はバッファごとに BufWinEnter などで登録されるため，VeryLazy だと起動時に開いたファイルで効かない
        event = { 'BufReadPost', 'BufNewFile' },
        config = function()
            vim.g.better_whitespace_filetypes_blacklist = { 'toggleterm', 'diff', 'qf', 'help', 'snacks_dashboard' }
            -- 保存時に行末の空白と末尾の余分な空行を確認なしで削除する
            vim.g.strip_whitespace_on_save = 1
            vim.g.strip_whitelines_at_eof = 1
            vim.g.strip_whitespace_confirm = 0
            vim.api.nvim_set_hl(0, 'ExtraWhitespace', { bg = '#CF572D' })
        end
    },
    -- Dims inactive windows so the focused one stands out when the screen is split
    {
        'levouh/tint.nvim',
        event = 'VeryLazy',
        opts = {
            -- Darker than the default (-40) so unfocused text fades further toward the black bg
            tint = -80,
            ---Limits tint to code editor windows by excluding floats and special buffers.
            ---tint applies its own copy of every highlight to a window via nvim_win_set_hl_ns, which
            ---bypasses the window's winhl, so floats like lazygit (NormalFloat -> LazyGitFloat) lost their bg.
            ---Special buffers (file tree, help, terminal, quickfix, Trouble) have a non-empty buftype.
            ---@param winid integer
            ---@return boolean
            window_ignore_function = function(winid)
                return vim.api.nvim_win_get_config(winid).relative ~= ''
                    or vim.bo[vim.api.nvim_win_get_buf(winid)].buftype ~= ''
            end,
        },
    },
    -- Shows the index and total count of search matches as virtual text next to each match
    {
        'kevinhwang91/nvim-hlslens',
        -- n/N/*/# start the lens explicitly, and `/` or `?` searches are picked up once the plugin is loaded
        keys = {
            -- n/N keep the previous `nzz`/`Nzz` behavior (formerly in config/keymaps.lua) so the match stays centered
            { 'n', [[<Cmd>execute('normal! ' . v:count1 . 'nzz')<CR><Cmd>lua require('hlslens').start()<CR>]], desc = 'Next match (hlslens)' },
            { 'N', [[<Cmd>execute('normal! ' . v:count1 . 'Nzz')<CR><Cmd>lua require('hlslens').start()<CR>]], desc = 'Prev match (hlslens)' },
            { '*', [[*<Cmd>lua require('hlslens').start()<CR>]], desc = 'Search word forward (hlslens)' },
            { '#', [[#<Cmd>lua require('hlslens').start()<CR>]], desc = 'Search word backward (hlslens)' },
            { 'g*', [[g*<Cmd>lua require('hlslens').start()<CR>]], desc = 'Search partial word forward (hlslens)' },
            { 'g#', [[g#<Cmd>lua require('hlslens').start()<CR>]], desc = 'Search partial word backward (hlslens)' },
        },
        event = 'CmdlineEnter',
        opts = {},
    },
    -- Pins the enclosing function/class header at the top so the current scope stays visible in long blocks
    {
        'nvim-treesitter/nvim-treesitter-context',
        event = { 'BufReadPost', 'BufNewFile' },
        dependencies = { 'nvim-treesitter/nvim-treesitter' },
        opts = {
            -- Capped so deeply nested code cannot push the context window over most of the screen
            max_lines = 3,
        },
    },
    -- Switches to absolute numbers in insert mode and unfocused windows, relative numbers otherwise
    {
        'myusuf3/numbers.vim',
        event = { 'BufReadPost', 'BufNewFile' },
        ---Sets the exclude list before the plugin script is sourced, since it is read when autocmds fire.
        ---Overrides the default list (unite/nerdtree etc.) with the special buffers used in this config,
        ---so numbers.vim does not force line numbers onto them.
        init = function()
            vim.g.numbers_exclude = {
                'NvimTree', 'toggleterm', 'snacks_dashboard', 'lazy', 'mason',
                'help', 'qf', 'TelescopePrompt', 'lazygit', 'DiffviewFiles', 'Avante',
            }
        end,
    },
    -- Shows a popup of the available follow-up keys after a prefix key such as <leader> is pressed
    {
        'folke/which-key.nvim',
        event = 'VeryLazy',
        ---@type wk.Opts
        opts = {
            preset = 'modern',
            -- Show the popup only after a pause, so it does not flash while typing a known sequence.
            -- Applied to the built-in marks/registers popups too (their default is 0ms).
            -- Kept below timeoutlen (1000ms) so the popup appears before an ambiguous mapping times out
            delay = 500,
            -- Group names for the LazyVim-style <leader> layout
            spec = {
                { '<leader>a', group = 'ai' },
                { '<leader>b', group = 'buffer' },
                { '<leader>c', group = 'code' },
                { '<leader>f', group = 'file/find' },
                { '<leader>g', group = 'git' },
                { '<leader>gh', group = 'hunks' },
                -- <leader>m は filetype 固有 (グループ名は after/ftplugin/*.lua でバッファごとに登録)
                { '<leader>p', group = 'paste', mode = { 'n', 'x' } },
                { '<leader>P', group = 'paste before', mode = { 'n', 'x' } },
                { '<leader>q', group = 'quit' },
                { '<leader>s', group = 'search' },
                { '<leader>t', group = 'terminal' },
                { '<leader>u', group = 'ui' },
                { '<leader>x', group = 'diagnostics/quickfix' },
                { '<leader>y', group = 'yank', mode = 'x' },
                -- Every <C-w> key also works after <leader>w, as in LazyVim
                { '<leader>w', group = 'windows', proxy = '<c-w>' },
            },
        },
        keys = {
            {
                '<leader>?',
                ---Shows the buffer-local keymaps, which are otherwise mixed into the global popup.
                function() require('which-key').show({ global = false }) end,
                desc = 'Buffer Local Keymaps (which-key)',
            },
        },
    },
    -- その他特定用途
    { 'eandrju/cellular-automaton.nvim', cmd = 'CellularAutomaton' },
}
