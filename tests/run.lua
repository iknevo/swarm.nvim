-- Run with: nvim -l tests/run.lua   (from the repo root)
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(vim.fn.fnamemodify(arg[0], ":p"))))
vim.opt.rtp:prepend(root)

local tmp = root .. "/tests/tmp"
vim.fn.delete(tmp, "rf")
vim.fn.mkdir(tmp, "p")
-- Keep history out of the real data dir.
vim.env.XDG_DATA_HOME = tmp .. "/data"

local config = require("swarm.config")
local templates = require("swarm.templates")
local project = require("swarm.project")
local pm = require("swarm.pm")
local location = require("swarm.location")
local picker = require("swarm.picker")
local history = require("swarm.history")

local failures, passed = 0, 0

local function check(name, got, want)
  if vim.deep_equal(got, want) then
    passed = passed + 1
  else
    failures = failures + 1
    print(("FAIL %s\n  want %s\n  got  %s"):format(name, vim.inspect(want), vim.inspect(got)))
  end
end

local function exists(path)
  return vim.uv.fs_stat(path) ~= nil
end

local function read(path)
  local f = assert(io.open(path, "rb"))
  local s = f:read("*a")
  f:close()
  return s
end

-- Runs a project end to end without the UI.
local function create(o)
  local t = assert(templates.get(o.template), "no template " .. o.template)
  local p = project.new(vim.tbl_extend("force", o, { template = t, location = o.location or tmp }))
  project.prepare(p)
  local script = project.script(p)
  if script then
    local res = vim.system({ "sh", "-c", script }, { cwd = p.location, text = true }):wait()
    if res.code ~= 0 then
      error(("%s failed: %s%s"):format(o.template, res.stdout or "", res.stderr or ""))
    end
  end
  project.finish(p)
  return p
end

-- Templates ----------------------------------------------------------------
config.setup({})
for _, t in ipairs(templates.builtin()) do
  check("valid " .. t.id, templates.validate(t), nil)
end
local ids = {}
for _, t in ipairs(templates.list()) do
  ids[#ids + 1] = t.id
end
check("builtin ids", ids, { "next", "vite", "sveltekit", "astro", "hono", "nest", "rust", "go", "python", "nvim-plugin", "empty" })
check("creates_dir default (cmd)", templates.get("next").creates_dir, true)
check("creates_dir default (files)", templates.get("empty").creates_dir, false)
check("creates_dir explicit", templates.get("go").creates_dir, false)

config.setup({
  disable = { "nest", "astro" },
  templates = {
    { id = "next", args = { "--yes" } },
    { id = "mine", name = "Mine", category = "Web", files = { ["x.txt"] = "{{name}}" } },
    { id = "broken" },
  },
})
local warned
local notify = vim.notify
vim.notify = function(msg)
  warned = msg
end
local list = templates.list()
vim.notify = notify
ids = {}
for _, t in ipairs(list) do
  ids[#ids + 1] = t.id
end
check("disable + add, grouped by category", ids, { "next", "vite", "sveltekit", "mine", "hono", "rust", "go", "python", "nvim-plugin", "empty" })
check("override merges onto builtin", templates.get("next").args, { "--yes" })
check("override keeps builtin fields", templates.get("next").name, "Next.js")
check("invalid template warns", warned ~= nil and warned:find("broken", 1, true) ~= nil, true)

config.setup({ templates = { solo = { name = "Solo", files = { ["a"] = "" } } } })
check("templates as a map", templates.get("solo").name, "Solo")
config.setup({})

-- Names ----------------------------------------------------------------------
check("vars plugin", project.vars("my-thing.nvim"), { name = "my-thing.nvim", module = "my-thing", snake = "my_thing", pascal = "MyThing" })
check("vars nvim- prefix", project.vars("nvim-foo_bar").pascal, "FooBar")
check("vars plain", project.vars("app").pascal, "App")

vim.fn.mkdir(tmp .. "/taken/sub", "p")
vim.fn.mkdir(tmp .. "/emptydir", "p")
vim.fn.writefile({}, tmp .. "/afile")
check("name ok", project.validate_name("fresh", tmp), nil)
check("name empty", project.validate_name("", tmp), "Enter a name")
check("name slash", project.validate_name("a/b", tmp), "Names can't contain /")
check("name space", project.validate_name("a b", tmp), "Names can't contain spaces")
check("name dash", project.validate_name("-x", tmp), "Names can't start with -")
check("name dot", project.validate_name("..", tmp), "Not a valid name")
check("name non-empty dir", project.validate_name("taken", tmp), "Already exists and isn't empty")
check("name empty dir ok", project.validate_name("emptydir", tmp), nil)
check("name capitals for npm", project.validate_name("Bad", tmp, templates.get("next")), "npm package names can't contain capital letters")
check("name capitals elsewhere", project.validate_name("Bad", tmp, templates.get("rust")), nil)
check("name file", project.validate_name("afile", tmp), "A file with this name already exists")

check("expand ~", project.expand("~/x/"), vim.fs.normalize(vim.env.HOME) .. "/x")
check("expand root", project.expand("/"), "/")

-- Commands -------------------------------------------------------------------
check("pm runner bun", pm.x("bun", "create-x@latest", "a"), { "bunx", "create-x@latest", "a" })
check("pm runner pnpm", pm.x("pnpm", "create-x"), { "pnpm", "dlx", "create-x" })
check("pm runner npm", pm.x("npm", "create-x"), { "npx", "-y", "create-x" })

local function cmds(o)
  local t = templates.get(o.template)
  return project.commands(project.new(vim.tbl_extend("force", o, { template = t, location = "/tmp/loc" })))
end
check("next cmd", cmds({ template = "next", name = "app", pm = "bun" }), {
  { "bunx", "create-next-app@latest", "app", "--use-bun" },
})
local vite = cmds({ template = "vite", name = "app", pm = "pnpm", variant = "vue-ts" })
check("vite create", vite[1], { "pnpm", "dlx", "create-vite@latest", "app", "--template", "vue-ts", "--no-immediate" })
check("vite install", { vite[2][1], vite[2][2], vite[2].cwd }, { "pnpm", "install", "/tmp/loc/app" })
check("vite default variant", cmds({ template = "vite", name = "a", pm = "npm" })[1][6], "react-ts")
check("rust lib", cmds({ template = "rust", name = "c", variant = "lib" }), { { "cargo", "new", "c", "--lib" } })
check("python package", cmds({ template = "python", name = "p", variant = "package" }), { { "uv", "init", "p", "--package" } })
check("python app", cmds({ template = "python", name = "p", variant = "app" }), { { "uv", "init", "p" } })
check("files-only has no commands", cmds({ template = "empty", name = "e" }), {})

config.setup({ templates = { { id = "next", args = { "--yes", "--src-dir" } } } })
check("args appended", cmds({ template = "next", name = "app", pm = "npm" })[1], {
  "npx", "-y", "create-next-app@latest", "app", "--use-npm", "--yes", "--src-dir",
})
config.setup({ templates = { { id = "r", name = "R", repo = "someone/thing" }, { id = "s", name = "S", cmd = "echo {{name}}" } } })
check("repo clone", cmds({ template = "r", name = "x" }), {
  { "git", "clone", "--depth", "1", "https://github.com/someone/thing.git", "x" },
})
check("string cmd runs in shell", cmds({ template = "s", name = "x" })[1][3], "echo x")
config.setup({})

check("cwd when the command creates the folder", project.new({ template = templates.get("next"), name = "a", location = "/l" }).cwd, "/l")
check("cwd when it doesn't", project.new({ template = templates.get("go"), name = "a", location = "/l" }).cwd, "/l/a")
check("display quotes", project.display({ "echo", "a b", "c" }), "echo 'a b' c")

local script = project.script(project.new({ template = templates.get("rust"), name = "it's", location = "/l" }))
check("script quotes args", script:find("'it'\\''s'", 1, true) ~= nil, true)

-- Creating -------------------------------------------------------------------
local e = create({ template = "empty", name = "plain" })
check("empty README", read(e.path .. "/README.md"), "# plain\n")
check("empty open", e.open, "README.md")
if vim.fn.executable("git") == 1 then
  check("empty git init", exists(e.path .. "/.git"), true)
end

local np = create({ template = "nvim-plugin", name = "demo-thing.nvim" })
for _, f in ipairs({ "plugin/demo-thing.lua", "lua/demo-thing/init.lua", "lua/demo-thing/config.lua", "lua/demo-thing/health.lua", "tests/run.lua", "README.md", ".gitignore" }) do
  check("plugin file " .. f, exists(np.path .. "/" .. f), true)
end
check("plugin placeholders", read(np.path .. "/plugin/demo-thing.lua"):find("{{", 1, true), nil)
check("plugin command name", read(np.path .. "/plugin/demo-thing.lua"):find('"DemoThing"', 1, true) ~= nil, true)
check("plugin open", np.open, "lua/demo-thing/init.lua")
local res = vim.system({ vim.v.progpath, "-l", "tests/run.lua" }, { cwd = np.path, text = true }):wait()
check("generated plugin tests pass", res.code, 0)

if vim.fn.executable("go") == 1 then
  local g = create({ template = "go", name = "gapp" })
  check("go mod", read(g.path .. "/go.mod"):match("^module (%S+)"), "gapp")
  check("go main", read(g.path .. "/main.go"):find("Hello from gapp", 1, true) ~= nil, true)
  check("go open", g.open, "main.go")
end
if vim.fn.executable("cargo") == 1 then
  check("rust bin open", create({ template = "rust", name = "rbin", variant = "bin" }).open, "src/main.rs")
  check("rust lib open", create({ template = "rust", name = "rlib", variant = "lib" }).open, "src/lib.rs")
end
if vim.fn.executable("uv") == 1 then
  check("uv app open", create({ template = "python", name = "pyapp", variant = "app" }).open, "main.py")
  check("uv package open", create({ template = "python", name = "py-pkg", variant = "package" }).open, "src/py_pkg/__init__.py")
end

-- A local folder template.
local src = tmp .. "/tpl"
vim.fn.mkdir(src .. "/src", "p")
vim.fn.writefile({ "hello {{name}}" }, src .. "/src/{{snake}}.txt")
vim.fn.writefile({ "#!/bin/sh" }, src .. "/run.sh")
vim.uv.fs_chmod(src .. "/run.sh", tonumber("755", 8))
config.setup({ templates = { { id = "local", name = "Local", source = src, open = "src/{{snake}}.txt" } } })
local lp = create({ template = "local", name = "my-copy" })
check("source copy + placeholders", read(lp.path .. "/src/my_copy.txt"), "hello my-copy\n")
check("source keeps mode", vim.uv.fs_stat(lp.path .. "/run.sh").mode % 512, tonumber("755", 8))
check("source open", lp.open, "src/my_copy.txt")
config.setup({})

-- A failing command and cleanup.
config.setup({ templates = { { id = "fail", name = "Fail", cmd = { "sh", "-c", "mkdir {{name}} && exit 3" } } } })
local fp = project.new({ template = templates.get("fail"), name = "broken", location = tmp })
project.prepare(fp)
local fr = vim.system({ "sh", "-c", project.script(fp) }, { text = true }):wait()
check("failing command exit code", fr.code, 3)
check("project was new", fp.existed, false)
local confirm = vim.fn.confirm
vim.fn.confirm = function()
  return 1
end
project.cleanup(fp)
vim.fn.confirm = confirm
check("cleanup removed it", exists(fp.path), false)
config.setup({})

-- Locations ------------------------------------------------------------------
check("typed ~", location.typed("~/foo"), vim.fs.normalize(vim.env.HOME) .. "/foo")
check("typed relative", location.typed("./x"), vim.fs.normalize(vim.fn.getcwd()) .. "/x")
check("not typed", location.typed("code"), nil)

config.setup({ project_dirs = { tmp, tmp .. "/does-not-exist" }, zoxide = 0 })
history.add(tmp .. "/taken", nil, 5)
history.add(tmp, "pnpm", 5)
check("history order + dedupe", history.read().locations, { tmp, tmp .. "/taken" })
check("history pm", history.read().pm, "pnpm")
local function names(list)
  local out = {}
  for _, it in ipairs(list) do
    out[#out + 1] = it.group .. ":" .. it.path:sub(#tmp + 2)
  end
  return out
end
local cwd_name = vim.fn.fnamemodify(vim.fn.getcwd(), ":t")
local loaded = location.load()
check("idle locations", #loaded.idle, 3)
check("idle cwd first", loaded.idle[1].group .. ":" .. vim.fn.fnamemodify(loaded.idle[1].path, ":t"), "Current directory:" .. cwd_name)
check("idle recent", names({ loaded.idle[2], loaded.idle[3] }), { "Recent:", "Recent:taken" })

-- A fake zoxide, and folders inside a project directory.
local proj = tmp .. "/proj"
for _, d in ipairs({ "proj/alpha", "proj/beta", "proj/.dot", "z1", "z2", "z3", ".cfg/zh" }) do
  vim.fn.mkdir(tmp .. "/" .. d, "p")
end
vim.fn.mkdir(tmp .. "/bin", "p")
vim.fn.writefile({
  "#!/bin/sh",
  "printf '%s\\n' " .. table.concat({ tmp .. "/.cfg/zh", tmp .. "/z1", tmp .. "/z2", tmp .. "/z3", proj }, " "),
}, tmp .. "/bin/zoxide")
vim.uv.fs_chmod(tmp .. "/bin/zoxide", tonumber("755", 8))
local path_env = vim.env.PATH
vim.env.PATH = tmp .. "/bin:" .. path_env
config.setup({ project_dirs = { proj }, zoxide = 2, history = 0 })
vim.fn.delete(tmp .. "/data", "rf")
loaded = location.load()
local idle = names(loaded.idle)
table.remove(idle, 1) -- cwd
check("idle: project dirs, then top zoxide without dot folders", idle, { "Project directories:proj", "Zoxide:z1", "Zoxide:z2" })
local all = names(loaded.all)
table.remove(all, 1)
check("search: all zoxide, then folders inside project dirs", all, {
  "Project directories:proj",
  "Zoxide:z1",
  "Zoxide:z2",
  "Zoxide:z3",
  "Project directories:proj/alpha",
  "Project directories:proj/beta",
})
config.setup({ project_dirs = {}, zoxide = 8, show_hidden = true })
check("show_hidden keeps dot folders", names(location.load().all)[2], "Zoxide:.cfg/zh")
config.setup({ project_dirs = {}, zoxide = 0 })
check("zoxide off", #location.load().all, 1)
vim.env.PATH = path_env
config.setup({})

check("children sorted, no dot folders", location.children(proj), { "alpha", "beta" })
check("children with hidden", location.children(proj, true), { ".dot", "alpha", "beta" })
check("browse folder", { location.browse(proj .. "/") }, { proj, "" })
check("browse fragment", { location.browse(proj .. "/al") }, { proj, "al" })
check("browse ~", { location.browse("~") }, { vim.fs.normalize(vim.env.HOME), "" })
check("browse root", { location.browse("/") }, { "/", "" })
check("browse not a path", { location.browse("code") }, { nil, "" })
check("is_hidden", { location.is_hidden("/a/.b/c"), location.is_hidden("/a/b.c") }, { true, false })

-- Picker helpers -------------------------------------------------------------
local items = { { search = "Next.js", group = "Web" }, { search = "Vite", group = "Web" }, { search = "Rust", group = "Lang" } }
local m = picker.fuzzy(items, "rs")
check("fuzzy match", #m == 1 and m[1].item.search, "Rust")
local rows = picker.grouped(picker.fuzzy(items, ""), "", function(it)
  return picker.row({ { it.search } }, { value = it })
end)
local kinds = {}
for _, r in ipairs(rows) do
  kinds[#kinds + 1] = r.kind
end
check("grouped headers", kinds, { "header", "item", "item", "info", "header", "item" })
check("match ranges", picker.match_ranges("Rust", { 0, 2 }, 5), { { 5, 6 }, { 7, 8 } })
local r = picker.row({ { "ab", "X" }, { "cd" } }, { right = { { "z", "Y" } }, width = 10 })
check("row right aligned", r.text, "abcd    z")
check("row hls", r.hls, { { 0, 2, "X" }, { 8, 9, "Y" } })

vim.fn.delete(tmp, "rf")
print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
