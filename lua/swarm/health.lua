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
  local optional = {
    { "git", "projects won't get `git init`" },
    { "zoxide", "no zoxide locations" },
    { "gh", "no GitHub repositories (<C-g> in the name step)" },
  }
  for _, tool in ipairs(optional) do
    if vim.fn.executable(tool[1]) == 1 then
      h.ok(tool[1] .. " found")
    else
      h.warn(("%s not found: %s"):format(tool[1], tool[2]))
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
