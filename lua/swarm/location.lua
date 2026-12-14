-- Where a project can go: the current directory, recent locations, your
-- project directories and zoxide's top directories.
local config = require("swarm.config")
local history = require("swarm.history")
local project = require("swarm.project")

local M = {}

local uv = vim.uv or vim.loop

local function is_dir(path)
  local s = uv.fs_stat(path)
  return s and s.type == "directory"
end

local function zoxide(limit)
  if not limit or limit == 0 or vim.fn.executable("zoxide") ~= 1 then
    return {}
  end
  local res = vim.system({ "zoxide", "query", "--list" }, { text = true }):wait(1000)
  if not res or res.code ~= 0 or not res.stdout then
    return {}
  end
  local out = {}
  for l in res.stdout:gmatch("[^\n]+") do
    if #out >= limit then
      break
    end
    out[#out + 1] = l
  end
  return out
end

--- Locations as picker items: { path, display, group, search }.
function M.items()
  local opts = config.options
  local items, seen = {}, {}
  local function add(path, group)
    path = project.expand(path)
    if seen[path] or not is_dir(path) then
      return
    end
    seen[path] = true
    local display = vim.fn.fnamemodify(path, ":~")
    items[#items + 1] = { path = path, display = display, group = group, search = display }
  end
  add(vim.fn.getcwd(), "Current directory")
  for _, l in ipairs(history.read().locations) do
    add(l, "Recent")
  end
  for _, d in ipairs(opts.project_dirs or {}) do
    add(d, "Project directories")
  end
  for _, d in ipairs(zoxide(opts.zoxide == true and 8 or tonumber(opts.zoxide) or 0)) do
    add(d, "Zoxide")
  end
  return items
end

--- If the query is a path ("~/x", "/x", "./x"), the location it names.
---@return string|nil
function M.typed(query)
  if query:match("^[~/]") or query:match("^%.%.?/") or query == "." or query == ".." then
    return project.expand(query)
  end
  return nil
end

return M
