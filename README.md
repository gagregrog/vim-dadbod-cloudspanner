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
  -- Eager so the autoload adapter and :checkhealth are discoverable on rtp
  -- before :DB / :DBUI is invoked. Nothing actually runs at load time — only
  -- files are added to the runtimepath.
  "gagregrog/vim-dadbod-cloudspanner",
  lazy = false,
  build = function()
    require("dadbod-cloudspanner.install").install()
  end,
  config = function()
    -- Idempotent fallback: ensures spanner-cli is installed on first load
    -- when `build` was skipped (e.g. local `dir = ...` plugins).
    require("dadbod-cloudspanner.install").ensure()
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

> **Why is the adapter not a `dependency` of vim-dadbod?** If it were, lazy.nvim
> wouldn't add its `lua/` and `autoload/` to runtimepath until the parent's
> trigger (`:DB`) fired — which means `:checkhealth dadbod-cloudspanner`
> couldn't find the healthcheck, and dadbod itself couldn't find the adapter
> on the first `:DB` invocation. Loading it eagerly is essentially free.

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

## Completion (vim-dadbod-completion)

If you have [vim-dadbod-completion](https://github.com/kristijanhusak/vim-dadbod-completion)
installed, this plugin registers a cloudspanner scheme with it so you get
table and column completion in `.sql` / `.dbout` buffers. Spanner's
`INFORMATION_SCHEMA.COLUMNS` is used for introspection, and the parser
handles `spanner-cli --table` output.

No setup required — the override installs lazily on first SQL-buffer entry.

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

- **Local `dir = ...` plugins skip `build` on first registration.** Lazy.nvim
  runs `build` as part of the install task — but for local plugins there is
  no install task because the source already exists on disk. The `config`
  hook above papers over this, but if you removed it, run:

  ```vim
  :Lazy build vim-dadbod-cloudspanner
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
