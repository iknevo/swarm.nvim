-- The template registry: built-ins merged with the user's templates.
local config = require("swarm.config")

local M = {}

M.BUILTIN_MODULES = {
  "swarm.templates.web",
  "swarm.templates.backend",
  "swarm.templates.apps",
  "swarm.templates.languages",
  "swarm.templates.neovim",
  "swarm.templates.other",
}

function M.builtin()
  local list = {}
  for _, mod in ipairs(M.BUILTIN_MODULES) do
    vim.list_extend(list, vim.deepcopy(require(mod)))
  end
  return list
end

---@return string|nil error
function M.validate(t)
  if type(t) ~= "table" then
    return "template must be a table"
  end
  if type(t.id) ~= "string" or t.id == "" then
    return "template needs an `id`"
  end
  if type(t.name) ~= "string" or t.name == "" then
    return ("template %q needs a `name`"):format(t.id)
  end
  if not (t.cmd or t.files or t.source or t.repo) then
    return ("template %q needs one of `cmd`, `files`, `source` or `repo`"):format(t.id)
  end
  if t.variants and (type(t.variants) ~= "table" or #t.variants == 0) then
    return ("template %q: `variants` must be a non-empty list"):format(t.id)
  end
  return nil
end

local function normalize(t)
  t.category = t.category or "Other"
  t.desc = t.desc or ""
  t.default_name = t.default_name or "my-project"
  if t.creates_dir == nil then
    -- Commands and clones make the folder themselves; files need it made first.
    t.creates_dir = (t.cmd ~= nil or t.repo ~= nil)
  end
  return t
end

local warned = {}

-- User templates as a list, or a map of id -> fields.
local function user_templates()
  local list = {}
  local src = config.options.templates or {}
  if vim.islist(src) then
    list = src
  else
    for id, t in pairs(src) do
      list[#list + 1] = vim.tbl_extend("force", { id = id }, t)
    end
    table.sort(list, function(a, b)
      return a.id < b.id
    end)
  end
  return list
end

--- All enabled templates, built-ins first, grouped so categories stay together.
function M.list()
  local list, by_id = {}, {}
  for _, t in ipairs(M.builtin()) do
    list[#list + 1] = t
    by_id[t.id] = t
  end
  for _, u in ipairs(user_templates()) do
    local base = u.id and by_id[u.id]
    if base then
      -- Override fields of a built-in.
      for k, v in pairs(u) do
        base[k] = v
      end
    else
      local err = M.validate(u)
      if err then
        if not warned[err] then
          warned[err] = true
          vim.notify("swarm: " .. err, vim.log.levels.WARN)
        end
      else
        local copy = vim.deepcopy(u)
        list[#list + 1] = copy
        by_id[copy.id] = copy
      end
    end
  end

  local disabled = {}
  for _, id in ipairs(config.options.disable or {}) do
    disabled[id] = true
  end

  -- Stable grouping by category, in order of first appearance.
  local order, groups = {}, {}
  for _, t in ipairs(list) do
    if not disabled[t.id] then
      normalize(t)
      if not groups[t.category] then
        groups[t.category] = {}
        order[#order + 1] = t.category
      end
      table.insert(groups[t.category], t)
    end
  end
  local out = {}
  for _, cat in ipairs(order) do
    vim.list_extend(out, groups[cat])
  end
  return out
end

---@param id string
function M.get(id)
  for _, t in ipairs(M.list()) do
    if t.id == id then
      return t
    end
  end
end

--- The template's own fixed location, if it has one (`location` field: a
--- path, or function(answers) returning one).
---@return string|nil absolute path
function M.location(t, answers)
  local loc = t.location
  if type(loc) == "function" then
    loc = loc(answers or {})
  end
  if type(loc) ~= "string" or loc == "" then
    return nil
  end
  return require("swarm.project").expand(loc)
end

--- Executables the template needs that aren't installed.
---@return string[]
function M.missing(t)
  local missing = {}
  for _, exe in ipairs(t.requires or {}) do
    if vim.fn.executable(exe) ~= 1 then
      missing[#missing + 1] = exe
    end
  end
  if t.uses_pm and #require("swarm.pm").installed() == 0 then
    missing[#missing + 1] = "bun/pnpm/npm"
  end
  if t.repo and vim.fn.executable("git") ~= 1 then
    missing[#missing + 1] = "git"
  end
  return missing
end

return M
