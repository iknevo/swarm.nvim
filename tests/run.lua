-- Run with: nvim -l tests/run.lua   (from the repo root)
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(vim.fn.fnamemodify(arg[0], ":p"))))
vim.opt.rtp:prepend(root)

-- Outside this repository: projects inside a git work tree don't get `git init`.
local tmp = vim.fs.normalize(vim.uv.fs_realpath(vim.fn.fnamemodify(vim.fn.tempname(), ":h")) .. "/swarm-tests-" .. vim.fn.getpid())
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

-- Runs commands one after another, like the runner but without a terminal.
local function run_commands(p)
  for _, argv in ipairs(project.commands(p)) do
    local cmd = vim.deepcopy(argv)
    cmd.cwd = nil
    local res = vim.system(cmd, { cwd = argv.cwd or p.cwd, text = true }):wait()
    if res.code ~= 0 then
      return res.code, (res.stdout or "") .. (res.stderr or "")
    end
  end
  return 0
end

-- Runs a project end to end without the UI.
local function create(o)
  local t = assert(templates.get(o.template), "no template " .. o.template)
  local p = project.new(vim.tbl_extend("force", o, { template = t, location = o.location or tmp }))
  project.prepare(p)
  local code, out = run_commands(p)
  if code ~= 0 then
    error(("%s failed: %s"):format(o.template, out))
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
check("builtin ids", ids, {
  "next", "vite", "sveltekit", "astro", "react-router", "tanstack-start", "nuxt", "t3",
  "next-shadcn", "turborepo", "three-gsap",
  "hono", "nest", "fastapi",
  "opentui", "flutter", "expo", "tauri", "ratatui",
  "bun", "rust", "go", "python",
  "nvim-plugin",
  "slidev", "github", "empty",
})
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
local function index_of(id)
  for i, v in ipairs(ids) do
    if v == id then
      return i
    end
  end
end
-- "mine" is in Web: after the built-in Web templates, before Backend.
check("user template grouped with its category", index_of("mine") == index_of("hono") - 1 and index_of("three-gsap") == index_of("mine") - 1, true)
check("disabled are gone", vim.tbl_contains(ids, "nest") or vim.tbl_contains(ids, "astro"), false)
check("override merges onto builtin", templates.get("next").args, { "--yes" })
check("override keeps builtin fields", templates.get("next").name, "Next.js")
check("invalid template warns", warned ~= nil and warned:find("broken", 1, true) ~= nil, true)

config.setup({ templates = { solo = { name = "Solo", files = { ["a"] = "" } } } })
check("templates as a map", templates.get("solo").name, "Solo")
check("no fixed location", templates.location(templates.get("solo")), nil)
check("fixed location", templates.location({ location = "~/themes/" }), vim.fs.normalize(vim.env.HOME) .. "/themes")
check("fixed location from answers", templates.location({ location = function(a)
  return "/srv/" .. a.k
end }, { k = "x" }), "/srv/x")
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
check("npm leading underscore", project.validate_name("_x", tmp, templates.get("vite")), "npm package names can't start with . or _")
check("npm odd characters", project.validate_name("a@b", tmp, templates.get("vite")), "npm package names can only contain a-z, 0-9, - . _")
check("npm ok", project.validate_name("my-app.v2", tmp, templates.get("vite")), nil)
check("cargo digit", project.validate_name("9lives", tmp, templates.get("rust")), "Crate names can't start with a digit")
check("cargo dot", project.validate_name("a.b", tmp, templates.get("rust")), "Crate names can only contain letters, digits, - and _")
check("python edge", project.validate_name("pkg-", tmp, templates.get("python")), "Python project names must start and end with a letter or digit")
check("python ok", project.validate_name("my_pkg.core", tmp, templates.get("fastapi")), nil)
check("dart dash", project.validate_name("my-app", tmp, templates.get("flutter")), "Dart package names use lowercase letters, digits and _ (my_app)")
check("dart reserved", project.validate_name("class", tmp, templates.get("flutter")), '"class" is reserved in Dart')
check("dart ok", project.validate_name("my_app2", tmp, templates.get("flutter")), nil)
check("go characters", project.validate_name("a+b", tmp, templates.get("go")), "Go module names can only contain letters, digits, - . _ ~")
check("no rule for plain templates", project.validate_name("Any.Name_1", tmp, templates.get("empty")), nil)
config.setup({ templates = { { id = "strict", name = "S", files = {}, name_rule = function(n)
  return n ~= "only" and "must be 'only'" or nil
end } } })
check("custom name rule", project.validate_name("x", tmp, templates.get("strict")), "must be 'only'")
check("custom name rule ok", project.validate_name("only", tmp, templates.get("strict")), nil)
config.setup({})
check("name file", project.validate_name("afile", tmp), "A file with this name already exists")

check("expand ~", project.expand("~/x/"), vim.fs.normalize(vim.env.HOME) .. "/x")
check("expand root", project.expand("/"), "/")

-- Commands -------------------------------------------------------------------
check("pm runner bun", pm.x("bun", "create-x@latest", "a"), { "bunx", "create-x@latest", "a" })
check("pm runner pnpm", pm.x("pnpm", "create-x"), { "pnpm", "dlx", "create-x" })
check("pm runner npm", pm.x("npm", "create-x"), { "npx", "-y", "create-x" })
check("pm add bun dev", pm.add("bun", { "a", "b" }, true), { "bun", "add", "--dev", "a", "b" })
check("pm add npm", pm.add("npm", { "a" }), { "npm", "install", "a" })
check("pm add pnpm dev", pm.add("pnpm", { "a" }, true), { "pnpm", "add", "-D", "a" })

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
check("opentui", cmds({ template = "opentui", name = "t", variant = "solid" }), {
  { "bunx", "create-tui@latest", "t", "--template", "solid" },
})
check("turborepo", cmds({ template = "turborepo", name = "m", pm = "pnpm" }), {
  { "pnpm", "dlx", "create-turbo@latest", "m", "--package-manager", "pnpm" },
})
check("next-shadcn", cmds({ template = "next-shadcn", name = "s", pm = "bun" })[1], {
  "bunx", "shadcn@latest", "create", "--template", "next", "--name", "s", "--no-monorepo",
})
local tg = cmds({ template = "three-gsap", name = "g", pm = "npm" })
check("three-gsap adds deps in the project", { tg[2][2], tg[2][3], tg[2].cwd, tg[3][3] }, { "install", "three", "/tmp/loc/g", "-D" })
check("bun blank", cmds({ template = "bun", name = "b", variant = "blank" }), { { "bun", "init", "--yes", "b" } })
check("bun react", cmds({ template = "bun", name = "b", variant = "react" })[1][4], "--react")
check("bun shadcn", cmds({ template = "bun", name = "b", variant = "shadcn" })[1][4], "--react=shadcn")
check("flutter", cmds({ template = "flutter", name = "my_app" }), { { "flutter", "create", "my_app" } })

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

check("repo url shorthand", project.repo_url("you/thing"), "https://github.com/you/thing.git")
check("repo url .git", project.repo_url(" you/thing.git "), "https://github.com/you/thing.git")
check("repo url full", project.repo_url("git@github.com:you/thing.git"), "git@github.com:you/thing.git")
local gh_t = templates.get("github")
check("github clone command", project.commands(project.new({ template = gh_t, name = "x", location = "/l", answers = { repo = "you/thing" } })), {
  { "git", "clone", "--depth", "1", "https://github.com/you/thing.git", "x" },
})
check("github default name", gh_t.default_name({ repo = "https://github.com/you/cool-thing.git" }), "cool-thing")
check("github default name shorthand", gh_t.default_name({ repo = "you/cool/" }), "cool")
local ask = gh_t.ask[1]
check("github repo ok", { ask.validate("you/thing"), ask.validate("https://x.dev/r.git"), ask.validate("git@host:a/b") }, {})
check("github repo bad", ask.validate("nonsense"), "Use user/repo or a git URL")

-- Creating -------------------------------------------------------------------
local e = create({ template = "empty", name = "plain" })
check("empty README", read(e.path .. "/README.md"), "# plain\n")
check("empty open", e.open, "README.md")
if vim.fn.executable("git") == 1 then
  check("empty git init", exists(e.path .. "/.git"), true)
  -- Inside another repository: no nested repo.
  local inner = create({ template = "empty", name = "inner", location = e.path })
  check("no git init inside a repo", exists(inner.path .. "/.git"), false)
  check("in_git_repo", { project.in_git_repo(e.path), project.in_git_repo(tmp) }, { true, false })
  -- Publishing: an initial commit only when there is none.
  local pub = project.new({ template = templates.get("empty"), name = "plain", location = tmp, github = "private" })
  check("publish commands", project.publish_commands(pub), {
    { "git", "add", "-A", cwd = e.path },
    { "git", "commit", "-q", "-m", "Initial commit", cwd = e.path },
    { "gh", "repo", "create", "plain", "--private", "--source", ".", "--push", cwd = e.path },
  })
  vim.system({ "git", "-c", "user.name=t", "-c", "user.email=t@t", "commit", "-q", "--allow-empty", "-m", "x" }, { cwd = e.path }):wait()
  pub.github = "public"
  check("publish with a commit already", project.publish_commands(pub), {
    { "gh", "repo", "create", "plain", "--public", "--source", ".", "--push", cwd = e.path },
  })
  pub.github = false
  check("publish off", project.publish_commands(pub), nil)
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
config.setup({ templates = {
  { id = "fail", name = "Fail", cmd = { "sh", "-c", "mkdir {{name}} && exit 3" } },
  { id = "ghost", name = "Ghost", cmd = { "true" } },
  { id = "inside", name = "Inside", creates_dir = false, files = { ["seed.txt"] = "{{name}}" }, cmd = { "sh", "-c", "cat seed.txt > seen.txt" } },
  { id = "over", name = "Over", cmd = { "sh", "-c", "mkdir {{name}} && echo old > {{name}}/a.txt" }, files = { ["a.txt"] = "new" } },
} })
local fp = project.new({ template = templates.get("fail"), name = "broken", location = tmp })
project.prepare(fp)
check("failing command exit code", (run_commands(fp)), 3)
check("project was new", fp.existed, false)
local confirm = vim.fn.confirm
vim.fn.confirm = function()
  return 1
end
project.cleanup(fp)
vim.fn.confirm = confirm
check("cleanup removed it", exists(fp.path), false)

-- The commands "worked" but made no folder: an error, not an empty project.
local ghost = project.new({ template = templates.get("ghost"), name = "nowhere", location = tmp })
project.prepare(ghost)
check("ghost commands succeed", (run_commands(ghost)), 0)
local ok_finish, ghost_err = pcall(project.finish, ghost)
check("missing folder is an error", { ok_finish, tostring(ghost_err):find("doesn't exist", 1, true) ~= nil }, { false, true })
check("missing folder isn't created", exists(ghost.path), false)

-- Files go in before commands that run inside the folder, after ones that create it.
local inside = create({ template = "inside", name = "seeded" })
check("files written before the command", read(inside.path .. "/seen.txt"), "seeded")
local over = create({ template = "over", name = "overlaid" })
check("files written over the scaffold", read(over.path .. "/a.txt"), "new")
config.setup({})

-- Locations ------------------------------------------------------------------
check("typed ~", location.typed("~/foo"), vim.fs.normalize(vim.env.HOME) .. "/foo")
check("typed relative", location.typed("./x"), vim.fs.normalize(vim.fn.getcwd()) .. "/x")
check("not typed", location.typed("code"), nil)

config.setup({ project_dirs = { tmp, tmp .. "/does-not-exist" }, zoxide = 0 })
history.add({ location = tmp .. "/taken", template = "go" }, 5)
history.add({ location = tmp, pm = "pnpm", template = "next" }, 5)
history.add({ location = tmp, template = "go" }, 5)
check("history templates, most recent first", history.read().templates, { "go", "next" })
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
