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

---@param o { template: table, variant?: string|table, name: string, location: string, pm?: string, answers?: table, github?: string|false }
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
    -- Answers to the template's `ask` questions, by key.
    answers = o.answers or {},
    -- "private" / "public" to create a GitHub repository afterwards.
    github = o.github or false,
    vars = M.vars(o.name),
  }
  p.cwd = t.creates_dir and p.location or p.path
  p.x = function(pkg, ...)
    return pm.x(p.pm or "npm", pkg, ...)
  end
  -- Adds dependencies inside the project: p.add({ "three" }), p.add({ "@types/three" }, true)
  p.add = function(packages, dev)
    local argv = pm.add(p.pm or "npm", packages, dev)
    argv.cwd = p.path
    return argv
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

--- What each ecosystem accepts as a project name. A template picks one with
--- `name_rule` (a key here, or its own function returning an error or nil).
M.NAME_RULES = {
  npm = function(name)
    if name:find("%u") then
      return "npm package names can't contain capital letters"
    end
    if name:find("^[._]") then
      return "npm package names can't start with . or _"
    end
    if name:find("[^%l%d%._%-]") then
      return "npm package names can only contain a-z, 0-9, - . _"
    end
    if #name > 214 then
      return "npm package names can't be longer than 214 characters"
    end
  end,
  cargo = function(name)
    if name:find("^%d") then
      return "Crate names can't start with a digit"
    end
    if name:find("[^%w_%-]") then
      return "Crate names can only contain letters, digits, - and _"
    end
  end,
  python = function(name)
    if name:find("[^%w%._%-]") then
      return "Python project names can only contain letters, digits, - . _"
    end
    if name:find("^[%._%-]") or name:find("[%._%-]$") then
      return "Python project names must start and end with a letter or digit"
    end
  end,
  dart = function(name)
    if not name:find("^[%l_][%l%d_]*$") then
      return "Dart package names use lowercase letters, digits and _ (my_app)"
    end
    local reserved = {
      ["abstract"] = 1, ["as"] = 1, ["assert"] = 1, ["async"] = 1, ["await"] = 1, ["break"] = 1, ["case"] = 1,
      ["catch"] = 1, ["class"] = 1, ["const"] = 1, ["continue"] = 1, ["default"] = 1, ["do"] = 1, ["else"] = 1,
      ["enum"] = 1, ["export"] = 1, ["extends"] = 1, ["false"] = 1, ["final"] = 1, ["finally"] = 1, ["for"] = 1,
      ["if"] = 1, ["import"] = 1, ["in"] = 1, ["is"] = 1, ["library"] = 1, ["new"] = 1, ["null"] = 1,
      ["return"] = 1, ["super"] = 1, ["switch"] = 1, ["this"] = 1, ["throw"] = 1, ["true"] = 1, ["try"] = 1,
      ["var"] = 1, ["void"] = 1, ["while"] = 1, ["with"] = 1, ["flutter"] = 1, ["test"] = 1,
    }
    if reserved[name] then
      return ("%q is reserved in Dart"):format(name)
    end
  end,
  go = function(name)
    if name:find("[^%w%._%-~]") then
      return "Go module names can only contain letters, digits, - . _ ~"
    end
    if name:find("^%.") then
      return "Go module names can't start with a dot"
    end
  end,
}

local function name_rule(t)
  local rule = t.name_rule
  if rule == nil and t.uses_pm then
    rule = "npm"
  end
  if type(rule) == "string" then
    rule = M.NAME_RULES[rule]
  end
  return type(rule) == "function" and rule or nil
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
  if name:find("[/\\]") then
    return "Names can't contain /"
  end
  if name:find("%s") then
    return "Names can't contain spaces"
  end
  if name:sub(1, 1) == "-" then
    return "Names can't start with -"
  end
  local rule = template and name_rule(template)
  local rule_err = rule and rule(name)
  if rule_err then
    return rule_err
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

--- "user/repo" as a GitHub URL; anything else (a URL, a path) as it is.
function M.repo_url(repo)
  repo = vim.trim(repo)
  if repo:find(":") or repo:sub(1, 1) == "/" or repo:sub(1, 1) == "~" then
    return repo
  end
  return "https://github.com/" .. repo:gsub("%.git$", "") .. ".git"
end

--- The commands to run, each an argv list with an optional `cwd` field.
---@param p SwarmProject
---@return table[]
function M.commands(p)
  local t = p.template
  local list
  if t.repo then
    local repo = type(t.repo) == "function" and t.repo(p) or t.repo
    list = { { "git", "clone", "--depth", "1", M.repo_url(repo), p.name } }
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

-- The template's own files: a copied `source` folder and `files`.
local function write_files(p)
  local t = p.template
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
end

--- Makes the folders the commands expect. Remembers whether the project
--- folder is new, so a failed run can offer to remove it.
---
--- When the commands run inside the project folder (`creates_dir = false`),
--- the template's files are written now, so a command like `bun install`
--- finds them. Otherwise they are written after the commands, on top of
--- what the scaffolder generated.
---@param p SwarmProject
function M.prepare(p)
  vim.fn.mkdir(p.location, "p")
  p.existed = uv.fs_stat(p.path) ~= nil
  if not p.template.creates_dir then
    vim.fn.mkdir(p.path, "p")
    write_files(p)
  end
end

local function is_dir(path)
  local s = uv.fs_stat(path)
  return s ~= nil and s.type == "directory"
end

--- Whether `path` is inside a git work tree (its own or a parent's).
function M.in_git_repo(path)
  if vim.fn.executable("git") ~= 1 then
    return false
  end
  local res = vim.system({ "git", "rev-parse", "--is-inside-work-tree" }, { cwd = path, text = true }):wait()
  return res.code == 0 and vim.trim(res.stdout or "") == "true"
end

--- Everything after the commands: files, the template's post hook, git init.
--- Errors if the commands finished without creating the project folder.
---@param p SwarmProject
function M.finish(p)
  local t = p.template
  if not is_dir(p.path) then
    error(("the commands finished, but %s doesn't exist"):format(vim.fn.fnamemodify(p.path, ":~")), 0)
  end
  if t.repo then
    vim.fn.delete(p.path .. "/.git", "rf")
  end
  if t.creates_dir then
    write_files(p)
  end
  local post = M.field(p, "post")
  if type(post) == "function" then
    post(p)
  end
  -- Not inside another repository: that would leave a repo within a repo.
  if config.options.git and t.git ~= false and vim.fn.executable("git") == 1 and not M.in_git_repo(p.path) then
    vim.system({ "git", "init", "-q" }, { cwd = p.path }):wait()
  end
  p.open = M.open_file(p)
end

--- Commands that put the project on GitHub: an initial commit if there is
--- none yet, then `gh repo create --push`. nil unless asked for.
---@param p SwarmProject
---@return table[]|nil
function M.publish_commands(p)
  if p.github ~= "private" and p.github ~= "public" then
    return nil
  end
  local cmds = {}
  local head = vim.system({ "git", "rev-parse", "--verify", "-q", "HEAD" }, { cwd = p.path }):wait()
  if head.code ~= 0 then
    cmds[#cmds + 1] = { "git", "add", "-A", cwd = p.path }
    cmds[#cmds + 1] = { "git", "commit", "-q", "-m", "Initial commit", cwd = p.path }
  end
  cmds[#cmds + 1] = { "gh", "repo", "create", p.name, "--" .. p.github, "--source", ".", "--push", cwd = p.path }
  return cmds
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
