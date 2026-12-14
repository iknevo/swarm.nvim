-- JavaScript package managers.
local M = {}

M.ORDER = { "bun", "pnpm", "npm", "yarn" }

function M.installed()
  local list = {}
  for _, name in ipairs(M.ORDER) do
    if vim.fn.executable(name) == 1 then
      list[#list + 1] = name
    end
  end
  return list
end

-- The command that downloads and runs a package's binary, like `npx`.
local RUNNERS = {
  bun = { "bunx" },
  pnpm = { "pnpm", "dlx" },
  npm = { "npx", "-y" },
  -- Yarn 1 has no `dlx`; npx is always there next to it.
  yarn = { "npx", "-y" },
}

---@param pm string
---@param pkg string e.g. "create-next-app@latest"
---@return string[]
function M.x(pm, pkg, ...)
  local argv = vim.deepcopy(RUNNERS[pm] or RUNNERS.npm)
  argv[#argv + 1] = pkg
  for _, a in ipairs({ ... }) do
    argv[#argv + 1] = a
  end
  return argv
end

--- The command that adds dependencies: `bun add`, `npm install`…
---@param pm string
---@param packages string[]
---@param dev boolean|nil as devDependencies
---@return string[]
function M.add(pm, packages, dev)
  local argv = { pm, pm == "npm" and "install" or "add" }
  if dev then
    argv[#argv + 1] = pm == "bun" and "--dev" or "-D"
  end
  vim.list_extend(argv, packages)
  return argv
end

return M
