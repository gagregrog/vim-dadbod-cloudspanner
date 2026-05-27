# vim-dadbod-cloudspanner

A [vim-dadbod](https://github.com/tpope/vim-dadbod) adapter for Google Cloud
Spanner (and the local Spanner emulator). Delegates query execution to
[`spanner-cli`](https://github.com/cloudspannerecosystem/spanner-cli).

Works with [vim-dadbod-ui](https://github.com/kristijanhusak/vim-dadbod-ui).

## Requirements

- `spanner-cli` on `PATH` — the plugin's `build` hook installs it via
  `go install` if Go is available.
- For real (non-emulator) Spanner, the usual `gcloud` authentication.

## Install (lazy.nvim)

```lua
{
  "gagregrog/vim-dadbod-cloudspanner",
  lazy = false, -- see "Why eager?" below
  build = function()
    require("dadbod-cloudspanner.install").install()
  end,
},
{
  "tpope/vim-dadbod",
  cmd = { "DB" },
},
{
  "kristijanhusak/vim-dadbod-ui",
  dependencies = { "tpope/vim-dadbod" },
  cmd = { "DBUI", "DBUIToggle", "DBUIAddConnection", "DBUIFindBuffer" },
},
```

Verify with `:checkhealth dadbod-cloudspanner`.

> **Why eager?** Lazy-loading via `dependencies` defers adding `lua/` and
> `autoload/` to the runtimepath until vim-dadbod itself loads. That breaks
> both `:checkhealth dadbod-cloudspanner` and the first `:DB` invocation.
> Loading eagerly only adds files to rtp — no code runs.

## URLs

```
cloudspanner://<project>/<instance>/<database>[?endpoint=<host:port>&key=value...]
```

Any `endpoint=` whose host is `localhost` or `127.0.0.1` causes
`SPANNER_EMULATOR_HOST` to be set automatically when invoking `spanner-cli`.

JDBC-style URLs are also accepted:

```
jdbc:cloudspanner:/projects/<p>/instances/<i>/databases/<d>
jdbc:cloudspanner://<endpoint>/projects/<p>/instances/<i>/databases/<d>
```

## Usage

Ad-hoc query:

```vim
:DB cloudspanner://my-project/my-instance/my-db?endpoint=localhost:9010 SELECT 1
```

Persistent connection — set `g:db` or, for dadbod-ui, `g:dbs`:

```lua
vim.g.dbs = {
  emulator = "cloudspanner://test-project/test-instance/test-db?endpoint=localhost:9010",
}
```

Then `:DBUI` opens the connections sidebar; queries from `.sql` buffers run via
`<Leader>S` (dadbod-ui's default execute binding) or `:%DB`.

## Completion (nvim-cmp)

This plugin ships its own SQL-aware [nvim-cmp](https://github.com/hrsh7th/nvim-cmp)
source — `vim-dadbod-cloudspanner-completion` — that returns context-appropriate
completions:

- After `FROM` / `JOIN` / `UPDATE` / `INSERT INTO`: tables only
- After `SELECT` / `WHERE` / `SET` / `ON` / `BY` / `HAVING`: columns scoped
  to the tables in scope (parsed from `FROM` clauses of the surrounding
  statement), plus aliases
- After `alias.` or `table.`: columns of that table only (alias-aware)
- Otherwise: tables + SQL keywords + columns from in-scope `FROM` tables

Tables are pre-fetched on SQL buffer entry; per-table column lists are
fetched lazily on first request and cached for the session.

### Setup

After `cmp.setup({...})` in your nvim-cmp config:

```lua
require('vim_dadbod_cloudspanner_completion').setup()

cmp.setup.filetype({ 'sql', 'dbout' }, {
  sources = cmp.config.sources(
    { { name = 'vim-dadbod-cloudspanner-completion' } },   -- priority group 1
    {                                            -- group 2: fallback
      { name = 'vim-dadbod-completion' },
      { name = 'buffer' },
    }
  ),
})
```

### Debugging

```vim
" Re-register the source (returns true on success).
:lua print(require('vim_dadbod_cloudspanner_completion').setup())

" Clear the in-memory table/column cache.
:lua require('vim_dadbod_cloudspanner_completion').clear_cache()

" Inspect what the SQL parser sees at the cursor.
:lua print(vim.inspect(require('vim_dadbod_cloudspanner_completion.context').analyze(
\  vim.api.nvim_get_current_buf(),
\  vim.api.nvim_get_current_line():sub(1, vim.fn.col('.') - 1)
\)))
```

### Limitations

The SQL context parser is heuristic — regex-style tokenization, not a real
grammar. Subqueries, CTEs, and deeply nested parens may be parsed
approximately. Open an issue (with the output of the `context.analyze`
debug command above) if completion misbehaves.

## Table helpers

The plugin ships default `g:db_ui_table_helpers.cloudspanner` entries so that
expanding a table in the dadbod-ui drawer offers `List`, `Columns`, `Indexes`,
`Primary Keys`, `Foreign Keys`, `Count`, and `Sample` — all backed by
Spanner's `INFORMATION_SCHEMA`.

Override any individual entry by setting `g:db_ui_table_helpers.cloudspanner`
in your config — user entries win.

## Troubleshooting

### `:checkhealth dadbod-cloudspanner` says `spanner-cli not found on PATH`

The `build` hook didn't successfully install it. Common causes:

- **You're using a local `dir = ...` or `dev = true` spec.** Lazy skips
  `build` for local plugins (no install task). Either run `:Lazy build
  vim-dadbod-cloudspanner` once, or add an `ensure()` config hook to your
  spec to auto-install on every load:

  ```lua
  config = function()
    require("dadbod-cloudspanner.install").ensure()
  end,
  ```

- **Go isn't on nvim's PATH.** nvim inherits its shell environment at launch.
  If you started nvim from a context without Go available, `go install` can't
  run. Check from inside nvim: `:echo system('which go')`. Fix by relaunching
  nvim from a shell with Go on PATH.

- **`$GOBIN` (or `$GOPATH/bin` / `~/go/bin`) is not on your PATH.** `go install`
  succeeded but the binary isn't reachable. Check with `ls ~/go/bin/spanner-cli`
  and add the directory to your shell's PATH.

After fixing any of the above, re-run `:Lazy build vim-dadbod-cloudspanner`
and then `:checkhealth dadbod-cloudspanner`.

### `:checkhealth dadbod-cloudspanner` says `No healthcheck found`

The plugin isn't on the runtimepath yet, which usually means it was registered
as a lazy-loaded dependency of another plugin. See the install example above —
this adapter should be its own top-level spec with `lazy = false`, not a
dependency of vim-dadbod.

## Manual install of spanner-cli

If `:Lazy build` cannot install it (no Go on PATH):

```sh
# Option 1: Go install
go install github.com/cloudspannerecosystem/spanner-cli@latest

# Option 2: Docker
git clone https://github.com/cloudspannerecosystem/spanner-cli.git
cd spanner-cli && docker build -t spanner-cli .
# Then provide a `spanner-cli` shim on PATH that wraps `docker run`.
```

## Credits

The adapter implementation originates from
[ajorgensen/dotfiles](https://github.com/ajorgensen/dotfiles/blob/main/nvim/.config/nvim/autoload/db/adapter/cloudspanner.vim).
This repo packages it as an installable plugin with auto-install and
`:checkhealth` support.
