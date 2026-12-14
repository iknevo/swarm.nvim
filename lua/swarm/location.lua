-- Where a project can go.
--
-- Before you type: the current directory, recent locations, your project
-- directories and zoxide's top directories. While you type: all of those,
-- plus every zoxide directory and the folders inside your project
-- directories. A typed path (~/…, /…, ./…) browses that folder instead.
local config = require("swarm.config")
local history = require("swarm.history")
local project = require("swarm.project")

local M = {}

local uv = vim.uv or vim.loop

local function is_dir(path)
  local s = uv.fs_stat(path)
  return s and s.type == "directory"
end

--- Whether any part of the path is a dot folder (~/.config/hypr).
function M.is_hidden(path)
  return path:find("/%.[^/]") ~= nil
end

local function zoxide_all()
  if not config.options.zoxide or config.options.zoxide == 0 or vim.fn.executable("zoxide") ~= 1 then
    return {}
  end
  local res = vim.system({ "zoxide", "query", "--list" }, { text = true }):wait(1000)
  if not res or res.code ~= 0 or not res.stdout then
    return {}
  end
  local out = {}
  for l in res.stdout:gmatch("[^\n]+") do
    out[#out + 1] = l
  end
  return out
end

--- Subfolders of `dir`, sorted by name. Dot folders only with `hidden`.
---@return string[] names
function M.children(dir, hidden)
  local names = {}
  local handle = uv.fs_scandir(dir)
  if not handle then
    return names
  end
  while true do
    local name, kind = uv.fs_scandir_next(handle)
    if not name then
      break
    end
    if kind == "link" then
      kind = is_dir(dir .. "/" .. name) and "directory" or "file"
    end
    if kind == "directory" and (hidden or name:sub(1, 1) ~= ".") then
      names[#names + 1] = name
    end
  end
  table.sort(names, function(a, b)
    return a:lower() < b:lower()
  end)
  return names
end

--- Locations as picker items { path, display, group, search }.
---@return { idle: table[], all: table[] } idle = shown before typing, all = searched
function M.load()
  local opts = config.options
  local hidden = opts.show_hidden
  local idle, all, seen = {}, {}, {}

  local function item(path, group)
    local display = vim.fn.fnamemodify(path, ":~")
    return { path = path, display = display, group = group, search = display }
  end
  local function add(path, group, show)
    path = project.expand(path)
    if seen[path] or not is_dir(path) then
      return
    end
    seen[path] = true
    local it = item(path, group)
    all[#all + 1] = it
    if show then
      idle[#idle + 1] = it
    end
  end

  add(vim.fn.getcwd(), "Current directory", true)
  for _, l in ipairs(history.read().locations) do
    add(l, "Recent", true)
  end
  local dirs = {}
  for _, d in ipairs(opts.project_dirs or {}) do
    d = project.expand(d)
    dirs[#dirs + 1] = d
    add(d, "Project directories", true)
  end

  local zlimit = tonumber(opts.zoxide) or (opts.zoxide == true and 8 or 0)
  local shown = 0
  for _, z in ipairs(zoxide_all()) do
    if hidden or not M.is_hidden(z) then
      local show = shown < zlimit and not seen[project.expand(z)]
      if show then
        shown = shown + 1
      end
      add(z, "Zoxide", show)
    end
  end

  for _, d in ipairs(dirs) do
    for _, name in ipairs(M.children(d, hidden)) do
      add(d .. "/" .. name, "Project directories", false)
    end
  end
  return { idle = idle, all = all }
end

-- On Windows, paths may be typed with backslashes and start with a drive.
local function slashes(query)
  if vim.fn.has("win32") == 1 then
    query = query:gsub("\\", "/")
  end
  return query
end

--- If the query is a path ("~/x", "/x", "./x", "C:/x"), the location it names.
---@return string|nil
function M.typed(query)
  query = slashes(query)
  if query:match("^[~/]") or query:match("^%.%.?/") or query:match("^%a:/") or query == "." or query == ".." then
    return project.expand(query)
  end
  return nil
end

--- Splits a typed path into the folder to browse and the part being typed:
--- "~/code/sa" -> "/home/you/code", "sa"; "~/code/" -> "/home/you/code", "".
---@return string|nil dir, string fragment
function M.browse(query)
  query = slashes(query)
  if not M.typed(query) then
    return nil, ""
  end
  if query == "." or query == ".." or query == "~" then
    return project.expand(query), ""
  end
  local dir, frag = query:match("^(.*/)([^/]*)$")
  if not dir then
    return nil, ""
  end
  return project.expand(dir), frag
end

return M
