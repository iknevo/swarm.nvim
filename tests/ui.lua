-- Drives the real picker and runner headless, through their key mappings.
-- Run with: nvim -l tests/ui.lua   (from the repo root)
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(vim.fn.fnamemodify(arg[0], ":p"))))
vim.opt.rtp:prepend(root)
vim.o.columns, vim.o.lines = 120, 40

local tmp = vim.fs.normalize(vim.uv.fs_realpath(vim.fn.fnamemodify(vim.fn.tempname(), ":h")) .. "/swarm-ui-" .. vim.fn.getpid())
vim.fn.delete(tmp, "rf")
vim.fn.mkdir(tmp .. "/bin", "p")
vim.env.XDG_DATA_HOME = tmp .. "/data"
-- So `git commit` works anywhere.
vim.env.GIT_AUTHOR_NAME, vim.env.GIT_AUTHOR_EMAIL = "t", "t@t"
vim.env.GIT_COMMITTER_NAME, vim.env.GIT_COMMITTER_EMAIL = "t", "t@t"

local swarm = require("swarm")
local picker = require("swarm.picker")
local api = vim.api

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
  local f = io.open(path, "rb")
  if not f then
    return nil
  end
  local s = f:read("*a")
  f:close()
  return s
end

-- Lets scheduled callbacks and job events run.
local function settle(ms)
  vim.wait(ms or 30, function()
    return false
  end, 10)
end

local function wait_for(cond, ms)
  return vim.wait(ms or 5000, cond, 20)
end

-- Presses a key by calling its buffer-local mapping in the current buffer.
local function press(lhs, mode)
  local map = vim.fn.maparg(lhs, mode or "i", false, true)
  assert(map and map.callback, ("no %s mapping for %s"):format(mode or "i", lhs))
  map.callback()
  settle()
end

local function type_text(text)
  picker.set_query(picker.query() .. text)
end

-- The text of the picker's list.
local function list_text()
  for _, w in ipairs(api.nvim_list_wins()) do
    local b = api.nvim_win_get_buf(w)
    if vim.bo[b].filetype == "swarm" then
      return table.concat(api.nvim_buf_get_lines(b, 0, -1, false), "\n")
    end
  end
  return ""
end

local function has(text)
  return list_text():find(text, 1, true) ~= nil
end

local function float_count()
  local n = 0
  for _, w in ipairs(api.nvim_list_wins()) do
    if api.nvim_win_get_config(w).relative ~= "" then
      n = n + 1
    end
  end
  return n
end

local function term_text()
  return table.concat(api.nvim_buf_get_lines(0, 0, -1, false), "\n")
end

local opened, notes = nil, {}
vim.notify = function(msg)
  notes[#notes + 1] = msg
end
local confirm_answer = 1
vim.fn.confirm = function()
  return confirm_answer
end

local CUSTOM = {
  { id = "ok-cmd", name = "OkCmd", cmd = { "sh", "-c", "mkdir {{name}} && echo hi > {{name}}/a.txt" }, open = "a.txt" },
  { id = "two", name = "Two", cmd = {
    { "sh", "-c", "mkdir {{name}} && echo one" },
    { "sh", "-c", "pwd > where.txt", cwd = tmp .. "/twice" },
  } },
  { id = "bad", name = "Bad", cmd = { "sh", "-c", "mkdir {{name}}; echo nope; exit 4" } },
  { id = "slow", name = "Slow", cmd = { "sh", "-c", "mkdir {{name}}; sleep 30" } },
  { id = "echo", name = "Echo", cmd = { "sh", "-c", "mkdir {{name}}; read line; echo \"$line\" > {{name}}/typed.txt" } },
  { id = "nope", name = "Nope", cmd = { "swarm-no-such-program", "x" } },
}

local function setup(extra)
  opened, notes = nil, {}
  swarm.setup(vim.tbl_deep_extend("force", {
    open = function(p)
      opened = p
    end,
    zoxide = 0,
    project_dirs = {},
    templates = CUSTOM,
  }, extra or {}))
end

-- Walks location → name for a template that is already chosen.
local function pick_location_and_name(name)
  picker.set_query(tmp .. "/")
  press("<CR>")
  type_text(name)
end

-- The whole flow, files only -------------------------------------------------
setup()
swarm.open()
check("picker opens", picker.is_open(), true)
check("two floats (input + list)", float_count(), 2)
check("templates listed by category", { has("Web"), has("Next.js"), has("Languages") }, { true, true, true })
type_text("empty")
check("filter keeps matches only", { has("Empty"), has("Next.js") }, { true, false })
press("<CR>")
check("location step", has("Current directory"), true)
picker.set_query(tmp .. "/")
check("typed path can be used", has("use this folder"), true)
press("<CR>")
check("name step shows the path", has(vim.fn.fnamemodify(tmp, ":~") .. "/my-project"), true)
check("name step says what happens", has("writes 1 file"), true)
type_text("bad name")
check("invalid name is explained", has("Names can't contain spaces"), true)
press("<CR>")
check("invalid name doesn't submit", { picker.is_open(), opened }, { true, nil })
picker.set_query("ui-one")
press("<CR>")
check("project opened", opened and opened.path, tmp .. "/ui-one")
check("file written", read(tmp .. "/ui-one/README.md"), "# ui-one\n")
check("open file resolved", opened and opened.open, "README.md")
check("picker closed", { picker.is_open(), float_count() }, { false, 0 })

-- Recent templates first -----------------------------------------------------
setup()
swarm.open()
check("recent group on top", list_text():match("^%s*Recent\n[^\n]*Empty") ~= nil, true)
picker.close()
setup({ recent_templates = 0 })
swarm.open()
check("recent group can be turned off", has("Recent"), false)

-- <CR> right after typing (before the list refreshed) ------------------------
api.nvim_buf_set_lines(0, 0, -1, false, { "rust" })
press("<CR>")
if vim.fn.executable("cargo") == 1 then
  check("submit uses what was typed", has("Binary"), true)
  -- Backspace on an empty input: back a step.
  press("<BS>")
  check("back to templates, filter kept", { picker.query(), has("Rust"), has("Binary") }, { "rust", true, false })
end
press("<Esc>")
check("escape closes", picker.is_open(), false)

-- A template's own question, and cloning -------------------------------------
if vim.fn.executable("git") == 1 then
  local src = tmp .. "/srcrepo"
  vim.fn.mkdir(src, "p")
  vim.fn.writefile({ "# from a repo" }, src .. "/README.md")
  vim.system({ "git", "init", "-q" }, { cwd = src }):wait()
  vim.system({ "git", "add", "-A" }, { cwd = src }):wait()
  vim.system({ "git", "commit", "-q", "-m", "first" }, { cwd = src }):wait()

  setup()
  swarm.open("github")
  check("ask step shows its hint", has("Cloned without its history"), true)
  type_text("nonsense")
  check("ask step validates", has("Use user/repo or a git URL"), true)
  press("<CR>")
  check("invalid answer doesn't continue", has("Cloned without its history"), true)
  picker.set_query(src)
  press("<CR>")
  check("after the question: location", has("Current directory"), true)
  picker.set_query(tmp .. "/")
  press("<CR>")
  check("name defaults to the repo's", has("/srcrepo"), true)
  check("which exists here, so it is refused", has("Already exists"), true)
  picker.set_query("cloned")
  press("<CR>")
  wait_for(function()
    return opened ~= nil
  end, 15000)
  check("clone opened", opened and opened.open, "README.md")
  check("clone has the files", read(tmp .. "/cloned/README.md"), "# from a repo\n")
  local log = vim.system({ "git", "log", "--oneline" }, { cwd = tmp .. "/cloned", text = true }):wait()
  check("clone starts with no history", log.code ~= 0 or vim.trim(log.stdout) == "", true)
end

-- A template with its own location skips the location step -----------------
setup({ templates = { { id = "fixed", name = "Fixed", location = tmp .. "/fixed-home", files = { ["f.txt"] = "x" } } } })
swarm.open("fixed")
check("fixed location: straight to the name step", { has("Current directory"), has(vim.fn.fnamemodify(tmp, ":~") .. "/fixed-home/my-project") }, { false, true })
press("<BS>")
check("back from there goes to the templates", has("Fixed"), true)
press("<Esc>")
swarm.create({ template = "fixed", name = "pinned" })
check("create() uses the fixed location", read(tmp .. "/fixed-home/pinned/f.txt"), "x")

-- Commands in the terminal ---------------------------------------------------
setup()
swarm.create({ template = "ok-cmd", location = tmp, name = "ran" })
check("runner float is open", float_count(), 1)
wait_for(function()
  return opened ~= nil
end)
check("command ran", read(tmp .. "/ran/a.txt"), "hi\n")
check("runner closed on success", float_count(), 0)

setup()
swarm.create({ template = "two", location = tmp, name = "twice" })
wait_for(function()
  return opened ~= nil
end)
check("second command ran in its own cwd", vim.trim(read(tmp .. "/twice/where.txt") or ""), tmp .. "/twice")

-- Keys typed into the terminal reach the command.
setup()
swarm.create({ template = "echo", location = tmp, name = "typed" })
wait_for(function()
  return exists(tmp .. "/typed")
end)
-- `nvim -l` has no typeahead loop, so the keys are sent straight to the job's
-- pty (what the terminal's input callback does with them).
local job
for _, ch in ipairs(api.nvim_list_chans()) do
  if ch.pty and ch.stream == "job" then
    job = ch.id
  end
end
vim.fn.chansend(job, "hello there\n")
wait_for(function()
  return opened ~= nil
end)
check("input reaches the command", vim.trim(read(tmp .. "/typed/typed.txt") or ""), "hello there")

-- Hold the output until <CR>.
setup({ runner = { hold = true } })
swarm.create({ template = "ok-cmd", location = tmp, name = "held" })
wait_for(function()
  return exists(tmp .. "/held/a.txt")
end)
settle(200)
check("held: not opened yet", { opened, float_count() }, { nil, 1 })
press("<CR>", "n")
check("held: opened after <CR>", opened and opened.path, tmp .. "/held")

-- A failing command: the window stays, "back" returns to the name step.
setup()
confirm_answer = 1 -- yes, remove the half-made folder
swarm.open("bad")
pick_location_and_name("failing")
press("<CR>")
wait_for(function()
  return term_text():find("exited with 4", 1, true) ~= nil
end)
check("failure is shown", term_text():find("nope", 1, true) ~= nil, true)
check("failure keeps the window", { float_count(), opened }, { 1, nil })
press("b", "n")
check("back reopens the name step", { picker.is_open(), picker.query() }, { true, "failing" })
check("back offered to clean up", exists(tmp .. "/failing"), false)
check("name step still knows the location", has(vim.fn.fnamemodify(tmp, ":~") .. "/failing"), true)
picker.close()

-- Without the wizard there is nowhere to go back to.
setup()
swarm.create({ template = "bad", location = tmp, name = "failing2" })
wait_for(function()
  return term_text():find("exited with 4", 1, true) ~= nil
end)
press("b", "n")
check("no going back without the wizard", { float_count(), picker.is_open() }, { 1, false })
press("q", "n")
check("q closes and cleans up", { float_count(), exists(tmp .. "/failing2") }, { 0, false })

-- A program that isn't installed.
setup()
swarm.create({ template = "nope", location = tmp, name = "missing-tool" })
wait_for(function()
  return term_text():find("not found", 1, true) ~= nil
end, 1000)
check("missing program is reported", term_text():find("swarm-no-such-program not found", 1, true) ~= nil, true)
press("q", "n")

-- Cancelling a run in progress.
setup()
swarm.create({ template = "slow", location = tmp, name = "cancelled" })
wait_for(function()
  return exists(tmp .. "/cancelled")
end)
press("<C-q>", "t")
check("cancel closes, cleans up, doesn't open", { float_count(), exists(tmp .. "/cancelled"), opened }, { 0, false, nil })
confirm_answer = 2 -- keep it
swarm.create({ template = "slow", location = tmp, name = "kept" })
wait_for(function()
  return exists(tmp .. "/kept")
end)
press("<C-q>", "t")
check("cancel can keep the folder", exists(tmp .. "/kept"), true)

-- The commands succeed but make no folder.
setup({ templates = { { id = "ghost", name = "Ghost", cmd = { "true" } } } })
swarm.create({ template = "ghost", location = tmp, name = "nowhere" })
wait_for(function()
  return #notes > 0
end)
check("missing folder: reported, not opened", { opened, notes[1] and notes[1]:find("doesn't exist", 1, true) ~= nil }, { nil, true })
check("missing folder: nothing created", exists(tmp .. "/nowhere"), false)

-- on_created errors are shown, and the project still opens.
setup({ on_created = function()
  error("boom")
end })
swarm.create({ template = "empty", location = tmp, name = "hooked" })
check("hook error reported", notes[1] and notes[1]:find("on_created failed", 1, true) ~= nil, true)
check("project still opens", opened and opened.name, "hooked")

-- Unsaved buffers are asked about before anything is created ----------------
setup({ open = "cd" })
local start_dir = vim.fn.getcwd()
local dirty = api.nvim_create_buf(true, false)
api.nvim_buf_set_name(dirty, tmp .. "/dirty.txt")
api.nvim_buf_set_lines(dirty, 0, -1, false, { "unsaved" })
swarm.open("empty")
pick_location_and_name("guarded")
confirm_answer = 3 -- Cancel
press("<CR>")
check("cancel: nothing created, still in the name step", { exists(tmp .. "/guarded"), picker.is_open(), picker.query() }, { false, true, "guarded" })
confirm_answer = 2 -- Discard
press("<CR>")
check("discard: created and switched", { exists(tmp .. "/guarded/README.md"), vim.fn.getcwd() }, { true, tmp .. "/guarded" })
check("discard: the old buffer is gone", api.nvim_buf_is_valid(dirty), false)
vim.cmd.cd(start_dir)
vim.cmd("silent! %bwipeout!")

-- GitHub: toggled in the name step, published with gh -----------------------
if vim.fn.executable("git") == 1 then
  vim.fn.writefile({ "#!/bin/sh", 'echo "$@" >> "' .. tmp .. '/gh.log"', 'echo "pwd=$(pwd)" >> "' .. tmp .. '/gh.log"' }, tmp .. "/bin/gh")
  vim.uv.fs_chmod(tmp .. "/bin/gh", tonumber("755", 8))
  local path_env = vim.env.PATH
  vim.env.PATH = tmp .. "/bin:" .. path_env

  setup()
  swarm.open("empty")
  pick_location_and_name("ui-gh")
  check("github is off by default", has("gh repo create"), false)
  press("<C-g>")
  check("<C-g> turns it on (private)", has("gh repo create ui-gh --private"), true)
  press("<C-g>")
  check("<C-g> again: public", has("gh repo create ui-gh --public"), true)
  press("<C-g>")
  check("<C-g> again: off", has("gh repo create"), false)
  press("<C-g>")
  press("<CR>")
  wait_for(function()
    return opened ~= nil
  end, 10000)
  local gh_log = read(tmp .. "/gh.log") or ""
  check("gh called", gh_log:find("repo create ui-gh --private --source . --push", 1, true) ~= nil, true)
  check("gh ran in the project", gh_log:find("pwd=" .. tmp .. "/ui-gh", 1, true) ~= nil, true)
  local commits = vim.system({ "git", "log", "--format=%s" }, { cwd = tmp .. "/ui-gh", text = true }):wait()
  check("initial commit made first", vim.trim(commits.stdout or ""), "Initial commit")

  -- A failing publish still opens the project.
  vim.fn.writefile({ "#!/bin/sh", "echo denied; exit 1" }, tmp .. "/bin/gh")
  setup({ github = "private" })
  swarm.create({ template = "empty", location = tmp, name = "ui-gh-fail" })
  wait_for(function()
    return term_text():find("exited with 1", 1, true) ~= nil
  end)
  check("failed publish waits", opened, nil)
  press("q", "n")
  check("failed publish: project kept and opened", { exists(tmp .. "/ui-gh-fail/README.md"), opened and opened.name }, { true, "ui-gh-fail" })
  check("failed publish: said so", notes[#notes]:find("GitHub repository wasn't created", 1, true) ~= nil, true)
  vim.env.PATH = path_env
end

vim.fn.delete(tmp, "rf")
print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
