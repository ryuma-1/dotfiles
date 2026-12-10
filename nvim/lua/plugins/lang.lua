return {
    -- 言語・環境固有プラグイン
    { 'mrcjkb/rustaceanvim', lazy = false },
    {
        'nvim-flutter/flutter-tools.nvim',
        ft = {'dart'},
        dependencies = { 'nvim-lua/plenary.nvim', 'stevearc/dressing.nvim' },
        opts = {},
    },
    -- Markdown 拡張
    {
        'MeanderingProgrammer/render-markdown.nvim',
        ft = { "markdown", "Avante" },
        opts = {
            file_types = { "markdown", "Avante" },
            -- The default falls back to registering an nvim-cmp source, whose require loads cmp and all its
            -- dependencies (~30ms) on opening a markdown file, though that source is not in cmp's sources.
            -- coq is not installed, so selecting it registers nothing
            completions = { coq = { enabled = true } },
            -- カーソル行も生テキストに戻さず描画したままにする
            anti_conceal = { enabled = false },
            bullet = {
                -- 既定では "1." の項目を treesitter 上の兄弟順で再採番するため，
                -- 空行で区切ったリストが連番扱いされ Insert モード (生テキスト) と番号がずれる．
                -- 採番は autolist.nvim に任せ，表示はテキストの番号をそのまま使う．
                ordered_icons = function(ctx) return vim.trim(ctx.value) end,
            },
            -- 複数行の $$ ブロックは展開結果が上に足されるだけで元の数式が残るため，
            -- 描画中 (Normal) は元の行を隠し，描画解除時 (Insert) に戻す．
            -- 隠した行に付いた展開結果 (virt_lines) も一緒に消えるので，ブロック直後の行へ付け替える
            on = {
                render = function(ctx)
                    local ns = vim.api.nvim_create_namespace('render_markdown_latex_hide')
                    local rm_ns = vim.api.nvim_create_namespace('render-markdown.nvim')
                    vim.api.nvim_buf_clear_namespace(ctx.buf, ns, 0, -1)
                    local parser = vim.treesitter.get_parser(ctx.buf, 'markdown', { error = false })
                    if not parser then return end
                    local last = vim.api.nvim_buf_line_count(ctx.buf) - 1
                    parser:for_each_tree(function(tree, ltree)
                        if ltree:lang() ~= 'latex' then return end
                        local s, _, e = tree:root():range()
                        if s == e then return end
                        local marks = vim.api.nvim_buf_get_extmarks(ctx.buf, rm_ns, { s, 0 }, { s, -1 }, { details = true })
                        for _, m in ipairs(marks) do
                            if m[4].virt_lines then
                                -- 最終行のブロックは直後の行が無いので直前の行の下に付ける
                                local row, above = e + 1, true
                                if row > last then row, above = s - 1, false end
                                if row >= 0 then
                                    vim.api.nvim_buf_set_extmark(ctx.buf, ns, row, 0,
                                        { virt_lines = m[4].virt_lines, virt_lines_above = above })
                                end
                            end
                        end
                        for row = s, e do
                            vim.api.nvim_buf_set_extmark(ctx.buf, ns, row, 0, { conceal_lines = '' })
                        end
                    end)
                end,
                clear = function(ctx)
                    vim.api.nvim_buf_clear_namespace(ctx.buf, vim.api.nvim_create_namespace('render_markdown_latex_hide'), 0, -1)
                end,
            },
            overrides = {
                buftype = {
                    -- Lspsaga hover (gh) is a nofile markdown buffer whose content is mostly a code block,
                    -- so the gray RenderMarkdownCode bg covered the black HoverNormal float almost entirely
                    nofile = { code = { disable_background = true } },
                },
            },
        },
    },
    {
        'iamcco/markdown-preview.nvim',
        cmd = { 'MarkdownPreview', 'MarkdownPreviewStop', 'MarkdownPreviewToggle' },
        ft = 'markdown',
        -- yarn is not installed globally, so run it through npx to avoid a build failure
        build = "cd app && npx --yes yarn install",
        init = function() vim.g.mkdp_filetypes = { "markdown" } end,
    },
    {
        'gaoDean/autolist.nvim',
        ft = 'markdown',
        -- <leader>ml (AutolistCycleNext) で「-」と「1.」を交互に切り替えるため cycle を 2 種類に絞る
        config = function() require('autolist').setup({ cycle = { '-', '1.' } }) end,
    },
    -- LaTeX 拡張 (VimTex)
    {
        'lervag/vimtex',
        -- vimtex は自前で遅延読み込みを行うため，lazy.nvim 側では遅延させない
        lazy = false,
        -- vim.g は読み込み前に設定する必要があるため，config ではなく init を使う
        init = function()
            if vim.fn.has('wsl') == 1 then
                vim.g.vimtex_view_method = 'wsl-open'
            else
                -- WezTerm の右ペインに tdf で表示する (tdf は PDF 更新を自動で再読込する)
                vim.g.vimtex_view_method = 'general'
                vim.g.vimtex_view_general_viewer = 'wezterm'
                vim.g.vimtex_view_general_options = 'cli split-pane --right --percent 50 -- tdf @pdf'
            end
            vim.g.vimtex_compiler_method = 'generic'
            vim.g.vimtex_compiler_generic = { command = 'make all' }
            -- warning のみのときは quickfix を自動で開かない (error 時は開く)
            vim.g.vimtex_quickfix_open_on_warning = 0
            -- 引用が無い文書で BibTeX (.blg) が出す無害なエラーを無視する
            vim.g.vimtex_quickfix_ignore_filters = { [[I found no \\citation commands]] }
        end
    },
    -- その他特定用途
    {
        "vinnymeller/swagger-preview.nvim",
        cmd = { "SwaggerPreview", "SwaggerPreviewStop", "SwaggerPreviewToggle" },
        build = "npm i",
        opts = {},
    }
}
