local M = {}

function M.check()
  local h = vim.health
  h.start("swarm")
  if vim.fn.has("nvim-0.10") == 1 then
    h.ok("Neovim " .. tostring(vim.version()))
  else
    h.error("Neovim 0.10+ is required")
  end
  local config = require("swarm.config").options
  if config.open == "restart" then
    if vim.fn.exists(":restart") == 2 then
      h.ok('open = "restart": :restart is available')
    else
      h.warn('open = "restart" needs Neovim 0.12 (:restart); falling back to "cd"')
    end
  end
  for _, exe in ipairs({ "git", "zoxide" }) do
    if vim.fn.executable(exe) == 1 then
      h.ok(exe .. " found")
    else
      h.warn(exe .. " not found" .. (exe == "git" and ": projects won't get `git init`" or ": no zoxide locations"))
    end
  end
  local pms = require("swarm.pm").installed()
  if #pms > 0 then
    h.ok("Package managers: " .. table.concat(pms, ", "))
  else
    h.warn("No JavaScript package manager (bun, pnpm, npm, yarn): JavaScript templates are unavailable")
  end

  h.start("swarm templates")
  local templates = require("swarm.templates")
  for _, t in ipairs(templates.list()) do
    local missing = templates.missing(t)
    if #missing == 0 then
      h.ok(("%s (%s)"):format(t.name, t.id))
    else
      h.warn(("%s (%s): needs %s"):format(t.name, t.id, table.concat(missing, ", ")))
    end
  end
end

return M
