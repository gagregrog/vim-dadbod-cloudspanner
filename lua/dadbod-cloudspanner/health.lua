-- :checkhealth dadbod-cloudspanner

local M = {}

function M.check()
  local health = vim.health
  health.start("vim-dadbod-cloudspanner")

  if vim.fn.executable("spanner-cli") == 1 then
    local out = vim.fn.system({ "spanner-cli", "--version" })
    if vim.v.shell_error == 0 then
      health.ok("spanner-cli: " .. vim.trim(out))
    else
      health.ok("spanner-cli is on PATH")
    end
  else
    health.error("spanner-cli not found on PATH", {
      "Run :Lazy build vim-dadbod-cloudspanner",
      "Or manually: go install github.com/cloudspannerecosystem/spanner-cli@latest",
      "Ensure $GOBIN (or $GOPATH/bin or ~/go/bin) is on your PATH",
    })
  end

  local adapter = vim.api.nvim_get_runtime_file("autoload/db/adapter/cloudspanner.vim", false)
  if #adapter > 0 then
    health.ok("adapter found: " .. adapter[1])
  else
    health.error("cloudspanner adapter not on runtimepath")
  end

  if vim.fn.exists(":DB") == 2 then
    health.ok("vim-dadbod is loaded (:DB is available)")
  else
    health.info("vim-dadbod is not loaded yet (lazy-loaded on :DB / :DBUI)")
  end
end

return M
