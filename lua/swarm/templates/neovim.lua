-- A Neovim plugin skeleton. Placeholders:
--   {{name}}   my-thing.nvim    (the folder / repo name)
--   {{module}} my-thing         (require("my-thing"))
--   {{snake}}  my_thing         (vim.g.loaded_my_thing)
--   {{pascal}} MyThing          (:MyThing)

local plugin = [[
if vim.g.loaded_{{snake}} then
  return
end
vim.g.loaded_{{snake}} = 1

vim.api.nvim_create_user_command("{{pascal}}", function(o)
  require("{{module}}").run(o.args ~= "" and o.args or nil)
end, {
  nargs = "?",
  desc = "{{pascal}}",
})
]]

local init = [[
local config = require("{{module}}.config")

local M = {}

---@param opts table|nil
function M.setup(opts)
  config.setup(opts)
end

---@param arg string|nil
function M.run(arg)
  vim.notify(config.options.greeting .. (arg and (", " .. arg) or ""), vim.log.levels.INFO, { title = "{{module}}" })
end

return M
]]

local config = [[
local M = {}

M.defaults = {
  greeting = "Hello from {{module}}",
}

M.options = vim.deepcopy(M.defaults)

function M.setup(opts)
  M.options = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts or {})
end

return M
]]

local health = [[
local M = {}

function M.check()
  vim.health.start("{{module}}")
  if vim.fn.has("nvim-0.10") == 1 then
    vim.health.ok("Neovim " .. tostring(vim.version()))
  else
    vim.health.error("Neovim 0.10+ is required")
  end
end

return M
]]

local tests = [[
-- Run with: nvim -l tests/run.lua   (from the repo root)
local root = vim.fs.dirname(vim.fs.dirname(vim.fs.normalize(vim.fn.fnamemodify(arg[0], ":p"))))
vim.opt.rtp:prepend(root)

local config = require("{{module}}.config")

local failures, passed = 0, 0

local function check(name, got, want)
  if vim.deep_equal(got, want) then
    passed = passed + 1
  else
    failures = failures + 1
    print(("FAIL %s\n  want %s\n  got  %s"):format(name, vim.inspect(want), vim.inspect(got)))
  end
end

check("defaults", config.options.greeting, "Hello from {{module}}")
config.setup({ greeting = "Hi" })
check("setup overrides", config.options.greeting, "Hi")

print(("%d passed, %d failed"):format(passed, failures))
os.exit(failures == 0 and 0 or 1)
]]

local readme = [[
# {{name}}

## Install

lazy.nvim:

```lua
{
  "you/{{name}}",
  cmd = "{{pascal}}",
  opts = {},
}
```

## Usage

`:{{pascal}}`

## Tests

```sh
nvim -l tests/run.lua
```
]]

return {
  {
    id = "nvim-plugin",
    name = "Neovim plugin",
    category = "Neovim",
    icon = 0xe7c5,
    color = "#57a143",
    desc = "plugin/, lua/, health, tests, README",
    default_name = "my-plugin.nvim",
    files = {
      ["plugin/{{module}}.lua"] = plugin,
      ["lua/{{module}}/init.lua"] = init,
      ["lua/{{module}}/config.lua"] = config,
      ["lua/{{module}}/health.lua"] = health,
      ["tests/run.lua"] = tests,
      ["README.md"] = readme,
      [".gitignore"] = "/tests/tmp/\n",
    },
    open = "lua/{{module}}/init.lua",
  },
}
