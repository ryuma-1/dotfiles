return {
    -- スニペットエンジン
    {
        'hrsh7th/vim-vsnip',
        event = 'InsertEnter',
        dependencies = { 'hrsh7th/vim-vsnip-integ', 'rafamadriz/friendly-snippets' },
        config = function()
            vim.g.vsnip_snippet_dir = vim.fn.stdpath('config') .. '/snippets'
            -- 日本語文章用スニペット (snippets/ja_writing.json) を markdown/tex で共有する．
            -- vsnip 既定の typescriptreact 等の設定を消さないよう，取り出して追記する
            -- nvim 版 vsnip ではこの値が filetype 自体を置き換えるため，元の filetype も列挙する
            local fts = vim.g.vsnip_filetypes
            fts.markdown = { 'markdown', 'ja_writing' }
            fts.tex = { 'tex', 'ja_writing' }
            vim.g.vsnip_filetypes = fts

            -- Option+l でスニペットの展開 or 前方ジャンプ (VSCode: editor.action.insertSnippet 相当)
            -- <Plug> マッピングの展開には remap = true が必須
            vim.keymap.set({ 'i', 's' }, '<M-l>', function()
                if vim.fn['vsnip#available'](1) == 1 then
                    return '<Plug>(vsnip-expand-or-jump)'
                end
                return '<M-l>'
            end, { expr = true, remap = true })

            -- Option+h でスニペットの後方ジャンプ
            vim.keymap.set({ 'i', 's' }, '<M-h>', function()
                if vim.fn['vsnip#jumpable'](-1) == 1 then
                    return '<Plug>(vsnip-jump-prev)'
                end
                return '<M-h>'
            end, { expr = true, remap = true })
        end
    },
    -- 補完エンジン本体とソース群
    {
        'hrsh7th/nvim-cmp',
        event = {'InsertEnter', 'CmdlineEnter'},
        dependencies = {
            'hrsh7th/cmp-nvim-lsp', 'hrsh7th/cmp-path', 'hrsh7th/cmp-buffer',
            'hrsh7th/cmp-cmdline', 'hrsh7th/cmp-vsnip', 'hrsh7th/cmp-calc',
            'hrsh7th/vim-vsnip', "onsails/lspkind.nvim", 'zbirenbaum/copilot-cmp',
        },
        config = function()
            vim.opt.completeopt = 'menu,menuone,noselect'
            local cmp = require('cmp')

            --- Shift the current line's indent by one 'shiftwidth' regardless of cursor position.
            --- <Tab> を素のまま流すとカーソル位置にタブ/空白が挿入されてしまうため，
            --- 行頭インデントのみを変更する Vim 標準の <C-t>/<C-d> を常に使う．
            --- @param key string '<C-t>' to indent, '<C-d>' to dedent
            local function shift_indent(key)
                vim.api.nvim_feedkeys(vim.api.nvim_replace_termcodes(key, true, false, true), 'n', false)
                -- Markdown の番号付きリストはインデント変更で採番が変わるため，
                -- feedkeys 処理後に autolist.nvim の再採番を走らせる
                if vim.bo.filetype == 'markdown' then
                    vim.schedule(function() vim.cmd('AutolistRecalculate') end)
                end
            end

            cmp.setup({
                snippet = { expand = function(args) vim.fn['vsnip#anonymous'](args.body) end },
                -- 入力中に自動で開かず，;; (下記) などで明示的に呼んだときだけ候補を出す
                completion = { autocomplete = false },
                window = { completion = cmp.config.window.bordered(), documentation = cmp.config.window.bordered() },
                mapping = cmp.mapping.preset.insert({
                    -- <Tab>/<S-Tab> はインデント調整専用とし，補完候補の選択や
                    -- 補完の手動トリガー，vsnip のジャンプとは責務を分離する
                    -- (これらを <Tab> に混在させると，インデント操作と AI/LSP の提案操作が
                    --  同じキーで衝突するため．候補選択は <C-n>/<C-p>，
                    --  vsnip のジャンプは <M-l>/<M-h> に割り当てる)
                    -- Insert モードでは補完メニュー表示中・行の途中・非リスト行などの状態に関わらず
                    -- インデント調整のみを行う (AutolistTab は行末以外でタブ文字を挿入してしまうため使わない．
                    -- cmp がバッファローカルの <Tab> を InsertEnter 毎に再設定するため Markdown もここで扱う)
                    ["<Tab>"] = cmp.mapping({
                        i = function() shift_indent('<C-t>') end,
                        s = function(fallback) fallback() end,
                    }),
                    ["<S-Tab>"] = cmp.mapping({
                        i = function() shift_indent('<C-d>') end,
                        s = function(fallback) fallback() end,
                    }),
                    -- メニュー非表示時に Vim 標準のキーワード補完へ fallback すると
                    -- cmp とは別の候補が出るため，cmp を開く
                    ["<C-n>"] = cmp.mapping(function()
                        if cmp.visible() then cmp.select_next_item() else cmp.complete() end
                    end, { 'i' }),
                    ["<C-p>"] = cmp.mapping(function()
                        if cmp.visible() then cmp.select_prev_item() else cmp.complete() end
                    end, { 'i' }),
                    ['<C-s>'] = cmp.mapping.complete(),
                    ['<C-c>'] = cmp.mapping.abort(),
                    ["<CR>"] = cmp.mapping({
                        i = function(fallback)
                            if cmp.visible() and cmp.get_active_entry() then
                                cmp.confirm({ behavior = cmp.ConfirmBehavior.Insert, select = false })
                            else fallback() end
                        end,
                        s = cmp.mapping.confirm({ select = true }),
                        c = cmp.mapping.confirm({ behavior = cmp.ConfirmBehavior.Insert, select = false }),
                    }),
                }),
                sources = cmp.config.sources({
                    { name = 'nvim_lsp' }, { name = 'vsnip' }, { name = 'path' },
                    { name = 'buffer', keyword_length = 3 },
                    { name = 'copilot' },
                    { name = 'calc' }, { name = "lazydev", group_index = 0 },
                }),
                formatting = {
                    fields = { "kind", "abbr", "menu" },
                    format = function(entry, vim_item)
                        local kind = require("lspkind").cmp_format({ mode = "symbol_text", maxwidth = 50 })(entry, vim_item)
                        local strings = vim.split(kind.kind, "%s", { trimempty = true })
                        kind.kind = " " .. (strings[1] or "") .. " "
                        kind.menu = "    (" .. (strings[2] or "") .. ")"
                        return kind
                    end,
                },
            })
            -- ;; で LSP と AI (Copilot) の候補だけを手動表示する
            vim.keymap.set('i', ';;', function()
                cmp.complete({ config = { sources = { { name = 'nvim_lsp' }, { name = 'copilot' } } } })
            end, { desc = 'Complete with LSP and Copilot' })
            cmp.setup.cmdline('/', { mapping = cmp.mapping.preset.cmdline(), sources = { { name = 'buffer' } } })
            cmp.setup.cmdline(':', { mapping = cmp.mapping.preset.cmdline(), sources = cmp.config.sources({ { name = 'path' }, { name = 'cmdline' } }) })
        end
    }
}
