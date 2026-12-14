local M = {}

---@class SwarmConfig
M.defaults = {
  -- Offered as locations in the picker (only the ones that exist are shown).
  project_dirs = { "~/code", "~/projects", "~/dev", "~/src" },
  -- How many zoxide directories to list before you type; all of them are
  -- searched once you do (0 or false to leave zoxide out).
  zoxide = 8,
  -- Include dot folders (~/.config/…) from zoxide and when browsing.
  show_hidden = false,
  -- How many locations you used recently to remember and offer first.
  history = 5,
  -- "ask" (only installed ones are offered), or one of "bun", "pnpm", "npm", "yarn".
  package_manager = "ask",
  -- How to open the new project:
  --   "restart": a fresh Neovim in the project (:restart, Neovim 0.12+; falls back to "cd")
  --   "cd":      wipe buffers and :cd into the project
  --   "tab":     open it in a new tab with :tcd
  --   function(project) ... end: do it yourself
  open = "restart",
  -- How many recently used templates to list first (0 to disable).
  recent_templates = 3,
  -- Run `git init` when the template did not create a repository and the
  -- project isn't inside another one.
  git = true,
  -- Create a GitHub repository for new projects with `gh`:
  -- false, "private" or "public". This is only the default: <C-g> in the
  -- name step changes it for one project.
  github = false,
  -- Write the project path to this file before switching, for a shell wrapper
  -- that cds there after Neovim exits (see README). nil = don't write.
  cwd_file = nil,
  -- Extra templates, or fields to override on built-in ones (matched by id).
  templates = {},
  -- Ids of built-in templates to hide.
  disable = {},
  -- Called after the project is created and before switching to it.
  ---@type fun(project: table)|nil
  on_created = nil,
  window = {
    width = 72, -- columns, or a fraction of the editor width if <= 1
    height = 16, -- max list rows, or a fraction of the editor height if <= 1
    border = nil, -- nil = 'winborder', or "rounded"
  },
  -- The terminal window the project is created in.
  runner = {
    width = 0.8,
    height = 0.75,
    -- Keep the output on screen after a successful run until you press <CR>.
    hold = false,
  },
  -- Nerd Font icons.
  icons = true,
}

M.options = vim.deepcopy(M.defaults)

-- Lists that replace the default instead of merging index by index.
local LISTS = { "project_dirs", "templates", "disable" }

function M.setup(opts)
  opts = opts or {}
  M.options = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), opts)
  for _, key in ipairs(LISTS) do
    if opts[key] then
      M.options[key] = opts[key]
    end
  end
end

return M
