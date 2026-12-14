-- A project being created: names, paths, the commands to run and the steps
-- after them. Nothing here touches the UI, so it can be tested headless.
local config = require("swarm.config")
local pm = require("swarm.pm")

local M = {}

local uv = vim.uv or vim.loop

---@param path string
---@return string absolute path without a trailing slash
function M.expand(path)
  path = vim.fn.fnamemodify(vim.fn.expand(path), ":p")
  path = vim.fs.normalize(path)
  if #path > 1 then
    path = path:gsub("/$", "")
  end
  return path
end

--- Names derived from the project name, used as {{placeholders}}.
---@param name string
function M.vars(name)
  local module = name:gsub("%.nvim$", ""):gsub("^nvim%-", "")
  local snake = module:gsub("[^%w]", "_")
  local pascal = module:gsub("[_%-%.%s]+(%w)", string.upper):gsub("^%l", string.upper)
  return { name = name, module = module, snake = snake, pascal = pascal }
end

local function substitute(s, vars)
  return (s:gsub("{{(%w+)}}", function(k)
    return vars[k]
  end))
end
M.substitute = substitute

---@class SwarmProject
---@field template table
---@field variant string|nil
---@field name string
---@field location string
---@field path string
---@field cwd string where the first command runs
---@field pm string|nil
---@field vars table
---@field x fun(pkg: string, ...): string[]

---@param o { template: table, variant?: string|table, name: string, location: string, pm?: string }
---@return SwarmProject
function M.new(o)
  local t = o.template
  local variant = o.variant
  if type(variant) == "string" then
    for _, v in ipairs(t.variants or {}) do
      if v.id == variant then
        variant = v
      end
    end
  end
  if t.variants and type(variant) ~= "table" then
    variant = t.variants[1]
  end
  local location = M.expand(o.location)
  local p = {
    template = t,
    variant = variant and variant.id or nil,
    variant_spec = variant,
    name = o.name,
    location = location,
    path = location .. "/" .. o.name,
    pm = o.pm,
    vars = M.vars(o.name),
  }
  p.cwd = t.creates_dir and p.location or p.path
  p.x = function(pkg, ...)
    return pm.x(p.pm or "npm", pkg, ...)
  end
  return p
end

--- A field from the variant, falling back to the template.
function M.field(p, key)
  local v = p.variant_spec
  if v and v[key] ~= nil then
    return v[key]
  end
  return p.template[key]
end

---@param name string
---@param location string
---@param template table|nil
---@return string|nil error
function M.validate_name(name, location, template)
  if name == "" then
    return "Enter a name"
  end
  if name == "." or name == ".." then
    return "Not a valid name"
  end
  if name:find("/", 1, true) then
    return "Names can't contain /"
  end
  if name:find("%s") then
    return "Names can't contain spaces"
  end
  if name:sub(1, 1) == "-" then
    return "Names can't start with -"
  end
  if template and template.uses_pm and name:find("%u") then
    return "npm package names can't contain capital letters"
  end
  local path = M.expand(location) .. "/" .. name
  local stat = uv.fs_stat(path)
  if stat then
    if stat.type ~= "directory" then
      return "A file with this name already exists"
    end
    if next(vim.fn.readdir(path)) ~= nil then
      return "Already exists and isn't empty"
    end
  end
  return nil
end

local function repo_url(repo)
  if repo:find(":") or repo:sub(1, 1) == "/" or repo:sub(1, 1) == "~" then
    return repo
  end
  return "https://github.com/" .. repo .. ".git"
end

--- The commands to run, each an argv list with an optional `cwd` field.
---@param p SwarmProject
---@return table[]
function M.commands(p)
  local t = p.template
  local list
  if t.repo then
    list = { { "git", "clone", "--depth", "1", repo_url(t.repo), p.name } }
  elseif t.cmd then
    list = type(t.cmd) == "function" and t.cmd(p) or vim.deepcopy(t.cmd)
    if type(list) == "string" then
      list = { { vim.o.shell, vim.o.shellcmdflag, list } }
    elseif type(list[1]) ~= "table" then
      list = { list }
    end
    for _, argv in ipairs(list) do
      for i, a in ipairs(argv) do
        argv[i] = substitute(tostring(a), p.vars)
      end
    end
  else
    return {}
  end
  local args = M.field(p, "args")
  if args and #args > 0 and list[1] then
    vim.list_extend(list[1], args)
  end
  return list
end

--- One command as a line of shell, for display.
function M.display(argv)
  local parts = {}
  for _, a in ipairs(argv) do
    parts[#parts + 1] = a:find("[%s'\"$`\\]") and vim.fn.shellescape(a) or a
  end
  return table.concat(parts, " ")
end

--- A shell script that runs the commands in order, echoing each one first.
---@param p SwarmProject
---@return string|nil
function M.script(p)
  local cmds = M.commands(p)
  if #cmds == 0 then
    return nil
  end
  local q = vim.fn.shellescape
  local lines = { "set -e" }
  for _, argv in ipairs(cmds) do
    lines[#lines + 1] = "cd " .. q(argv.cwd or p.cwd)
    lines[#lines + 1] = ("printf '\\033[2m$ %%s\\033[0m\\n\\n' %s"):format(q(M.display(argv)))
    local escaped = {}
    for i, a in ipairs(argv) do
      escaped[i] = q(a)
    end
    lines[#lines + 1] = table.concat(escaped, " ")
  end
  return table.concat(lines, "\n")
end

--- Makes the folders the commands expect. Remembers whether the project
--- folder is new, so a failed run can offer to remove it.
---@param p SwarmProject
function M.prepare(p)
  vim.fn.mkdir(p.location, "p")
  p.existed = uv.fs_stat(p.path) ~= nil
  if not p.template.creates_dir then
    vim.fn.mkdir(p.path, "p")
  end
end

local function write_file(path, text)
  vim.fn.mkdir(vim.fs.dirname(path), "p")
  local f = assert(io.open(path, "wb"))
  f:write(text)
  f:close()
end

local function read_file(path)
  local f = io.open(path, "rb")
  if not f then
    return nil
  end
  local s = f:read("*a")
  f:close()
  return s
end

-- Copies a local template folder, filling in placeholders in names and text files.
local function copy_source(src, p)
  src = M.expand(src)
  for rel, kind in vim.fs.dir(src, { depth = math.huge }) do
    if kind == "file" and not rel:match("^%.git/") then
      local text = read_file(src .. "/" .. rel) or ""
      if not text:sub(1, 8192):find("\0", 1, true) then
        text = substitute(text, p.vars)
      end
      local dest = p.path .. "/" .. substitute(rel, p.vars)
      write_file(dest, text)
      local stat = uv.fs_stat(src .. "/" .. rel)
      if stat then
        uv.fs_chmod(dest, stat.mode)
      end
    end
  end
end

--- Everything after the commands: files, the template's post hook, git init.
---@param p SwarmProject
function M.finish(p)
  local t = p.template
  vim.fn.mkdir(p.path, "p")
  if t.repo then
    vim.fn.delete(p.path .. "/.git", "rf")
  end
  if t.source then
    copy_source(t.source, p)
  end
  local files = M.field(p, "files")
  if type(files) == "function" then
    files = files(p)
  end
  for rel, text in pairs(files or {}) do
    write_file(p.path .. "/" .. substitute(rel, p.vars), substitute(text, p.vars))
  end
  local post = M.field(p, "post")
  if type(post) == "function" then
    post(p)
  end
  if config.options.git and t.git ~= false and vim.fn.executable("git") == 1 then
    if not uv.fs_stat(p.path .. "/.git") then
      vim.system({ "git", "init", "-q" }, { cwd = p.path }):wait()
    end
  end
  p.open = M.open_file(p)
end

--- The file to open: the first of the template's `open` candidates that exists.
---@param p SwarmProject
---@return string|nil relative path
function M.open_file(p)
  local open = M.field(p, "open")
  if type(open) == "function" then
    open = open(p)
  end
  if type(open) == "string" then
    open = { open }
  end
  for _, rel in ipairs(open or {}) do
    rel = substitute(rel, p.vars)
    if uv.fs_stat(p.path .. "/" .. rel) then
      return rel
    end
  end
  return nil
end

--- Offers to delete the project folder after a failed or cancelled run,
--- but only if this run created it.
---@param p SwarmProject
function M.cleanup(p)
  if p.existed or not uv.fs_stat(p.path) then
    return
  end
  local short = vim.fn.fnamemodify(p.path, ":~")
  if vim.fn.confirm(("Remove the partially created %s?"):format(short), "&Yes\n&No", 2) == 1 then
    vim.fn.delete(p.path, "rf")
  end
end

return M
