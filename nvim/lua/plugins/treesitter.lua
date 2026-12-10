return {
    -- 構文ハイライト (Treesitter)
    {
        'nvim-treesitter/nvim-treesitter',
        lazy = false,
        build = ':TSUpdate',
        config = function()
            ---Parsers to install automatically.
            ---Kept minimal on purpose; only the languages needed for TS/JS, Go, Rust, Ruby, Python, Shell, LaTeX, HTML, CSS and JSON.
            local ensure_parsers = { 'typescript', 'tsx', 'javascript', 'go', 'rust', 'ruby', 'python', 'bash', 'latex', 'html', 'css', 'json' }

            ---Install the configured parsers with nvim-treesitter.
            ---Already installed parsers are a no-op, so this is safe on every startup.
            local function install_parsers()
                local ok, err = pcall(function()
                    require('nvim-treesitter').install(ensure_parsers)
                end)
                if not ok then
                    vim.notify('nvim-treesitter: parser install failed: ' .. tostring(err), vim.log.levels.ERROR)
                end
            end

            ---Make sure the tree-sitter CLI exists, then install parsers.
            ---The main branch of nvim-treesitter needs the CLI to build parsers, and
            ---Mason installs it asynchronously, so parsers must wait for it to finish.
            local function ensure_cli_and_parsers()
                if vim.fn.executable('tree-sitter') == 1 then
                    install_parsers()
                    return
                end

                local ok, registry = pcall(require, 'mason-registry')
                if not ok then
                    vim.notify('nvim-treesitter: tree-sitter CLI not found and mason-registry is unavailable',
                        vim.log.levels.WARN)
                    return
                end

                -- The registry may not be cached yet on a fresh environment,
                -- so refresh it before looking the package up.
                -- schedule_wrap is required because Mason may invoke the callback
                -- from a luv context on failure, where vim.notify/vim.fn raise E5560.
                registry.refresh(vim.schedule_wrap(function(refresh_ok, refresh_err)
                    if not refresh_ok then
                        -- Keep going: a previously cached registry may still be usable,
                        -- but the user must know the refresh did not succeed.
                        vim.notify('nvim-treesitter: Mason registry refresh failed ('
                            .. tostring(refresh_err) .. '); trying cached registry', vim.log.levels.WARN)
                    end

                    local found, pkg = pcall(registry.get_package, 'tree-sitter-cli')
                    if not found then
                        vim.notify('nvim-treesitter: tree-sitter-cli not found in Mason registry: '
                            .. tostring(pkg), vim.log.levels.WARN)
                        return
                    end
                    if pkg:is_installed() then
                        -- Installed by Mason but not on PATH, so parsers cannot be built.
                        vim.notify('nvim-treesitter: tree-sitter-cli is installed but not executable from PATH',
                            vim.log.levels.WARN)
                        return
                    end

                    if pkg:is_installing() then
                        -- Package:install asserts on concurrent installs, so do not call it;
                        -- parsers will be installed on the next startup.
                        vim.notify('nvim-treesitter: tree-sitter-cli is already being installed by Mason; '
                            .. 'restart Neovim after it finishes to install parsers', vim.log.levels.WARN)
                        return
                    end

                    vim.notify('nvim-treesitter: installing tree-sitter-cli via Mason...')
                    pkg:install(nil, vim.schedule_wrap(function(success, err)
                        if not success then
                            vim.notify('nvim-treesitter: failed to install tree-sitter-cli via Mason ('
                                .. tostring(err) .. '); parsers were not installed', vim.log.levels.WARN)
                        elseif vim.fn.executable('tree-sitter') ~= 1 then
                            vim.notify('nvim-treesitter: tree-sitter-cli installed but not found on PATH',
                                vim.log.levels.WARN)
                        else
                            install_parsers()
                        end
                    end))
                end))
            end

            -- Deferred off the startup path: it pulls in mason, and the CLI lookup needs
            -- mason's bin dir on PATH, which mason adds only once it is loaded
            vim.api.nvim_create_autocmd('User', {
                pattern = 'VeryLazy',
                once = true,
                callback = function()
                    pcall(require, 'mason')
                    ensure_cli_and_parsers()
                end,
            })

            vim.api.nvim_create_autocmd("FileType", {
                group = vim.api.nvim_create_augroup("vim-treesitter-start", {}),
                callback = function(args)
                    -- vimtex's regex syntax is used instead: the latex highlight query takes ~350ms to compile
                    if args.match == 'tex' then return end
                    -- Compiling a highlight query blocks for up to ~250ms (typescript), so the first screen
                    -- is drawn before it and the highlights follow
                    vim.schedule(function()
                        if vim.api.nvim_buf_is_valid(args.buf) then pcall(vim.treesitter.start, args.buf) end
                    end)
                end,
            })
        end
    },
}
