-- Installer for spanner-cli, the binary this adapter shells out to.
-- Called from the lazy.nvim `build` hook and reusable via :checkhealth.

local M = {}

local PACKAGE = "github.com/cloudspannerecosystem/spanner-cli@latest"
local DOCKER_REPO = "https://github.com/cloudspannerecosystem/spanner-cli.git"

local function executable(bin)
  return vim.fn.executable(bin) == 1
end

-- Where `go install` will drop the binary, in priority order.
local function go_bin_dir()
  if vim.env.GOBIN and vim.env.GOBIN ~= "" then return vim.env.GOBIN end
  if vim.env.GOPATH and vim.env.GOPATH ~= "" then return vim.env.GOPATH .. "/bin" end
  if vim.env.HOME then return vim.env.HOME .. "/go/bin" end
  return nil
end

function M.is_installed()
  return executable("spanner-cli")
end

-- Silent no-op when spanner-cli is already on PATH; otherwise installs it.
-- Intended for the `config` hook so first-startup installs happen without
-- requiring an explicit :Lazy build.
function M.ensure()
  if M.is_installed() then return end
  M.install()
end

function M.install()
  if M.is_installed() then
    vim.notify("[dadbod-cloudspanner] spanner-cli is already installed", vim.log.levels.INFO)
    return
  end

  if executable("go") then
    vim.notify("[dadbod-cloudspanner] installing spanner-cli via `go install`...", vim.log.levels.INFO)
    local out = vim.fn.system({ "go", "install", PACKAGE })
    if vim.v.shell_error ~= 0 then
      error("[dadbod-cloudspanner] `go install " .. PACKAGE .. "` failed:\n" .. out)
    end

    if M.is_installed() then
      vim.notify("[dadbod-cloudspanner] spanner-cli installed", vim.log.levels.INFO)
      return
    end

    -- Binary built but not yet on PATH — point the user at GOBIN.
    local gbp = go_bin_dir()
    local hint = gbp and (" Add `" .. gbp .. "` to your PATH.") or ""
    error("[dadbod-cloudspanner] spanner-cli built but is not on PATH." .. hint)
  end

  error(table.concat({
    "[dadbod-cloudspanner] cannot install spanner-cli automatically: `go` is not on PATH.",
    "Install one of:",
    "  - Go 1.16+ (https://go.dev/dl/) then run :Lazy build vim-dadbod-cloudspanner",
    "  - Or build the docker image manually:",
    "      git clone " .. DOCKER_REPO,
    "      cd spanner-cli && docker build -t spanner-cli .",
    "    (Note: using docker requires a `spanner-cli` wrapper on PATH.)",
  }, "\n"))
end

return M
