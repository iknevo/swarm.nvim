-- Moving into the new project.
local config = require("swarm.config")

local M = {}

local api = vim.api

function M.can_restart()
  return vim.fn.exists(":restart") == 2 and #api.nvim_list_uis() > 0
end

local function modified_buffers()
  local list = {}
  for _, b in ipairs(api.nvim_list_bufs()) do
    if vim.bo[b].buflisted and vim.bo[b].modified then
      list[#list + 1] = b
    end
  end
  return list
end

--- Asks what to do with unsaved buffers.
---@return boolean ok to continue
local function handle_unsaved()
  local mod = modified_buffers()
  if #mod == 0 then
    return true
  end
  local choice = vim.fn.confirm(
    ("%d buffer%s with unsaved changes."):format(#mod, #mod == 1 and " has" or "s have"),
    "&Save all\n&Discard\n&Cancel",
    1
  )
  if choice == 1 then
    vim.cmd("silent! wall")
    return #modified_buffers() == 0
  end
  return choice == 2
end

--- Whether opening the project `how` replaces the current session, so
--- unsaved buffers matter.
local function replaces_session(how)
  how = how or config.options.open
  return type(how) ~= "function" and how ~= "tab"
end

--- Asked before anything is created, so "Cancel" really cancels.
---@return "ok"|"discard"|nil nil = cancelled
function M.preflight(how)
  if not replaces_session(how) then
    return "ok"
  end
  local mod = modified_buffers()
  if #mod == 0 then
    return "ok"
  end
  local choice = vim.fn.confirm(
    ("%d buffer%s unsaved changes, and the new project opens in place of this session."):format(
      #mod,
      #mod == 1 and " has" or "s have"
    ),
    "&Save all\n&Discard\n&Cancel",
    1
  )
  if choice == 1 then
    vim.cmd("silent! wall")
    return #modified_buffers() == 0 and "ok" or nil
  end
  return choice == 2 and "discard" or nil
end

local function write_cwd_file(path)
  local file = config.options.cwd_file
  if not file then
    return
  end
  file = vim.fn.expand(file)
  vim.fn.mkdir(vim.fs.dirname(file), "p")
  local f = io.open(file, "w")
  if f then
    f:write(path)
    f:close()
  end
end

--- Lua run by the new Neovim: cd in, open the file, say what happened.
function M.arrival(p)
  local parts = { ("vim.cmd.cd(vim.fn.fnameescape(%s))"):format(vim.inspect(p.path)) }
  if p.open then
    parts[#parts + 1] = ("vim.cmd.edit(vim.fn.fnameescape(%s))"):format(vim.inspect(p.open))
  end
  local msg = ("Created %s (%s)"):format(p.name, p.template.name)
  parts[#parts + 1] = ("vim.schedule(function() vim.notify(%s, vim.log.levels.INFO, { title = 'swarm' }) end)"):format(
    vim.inspect(msg)
  )
  return table.concat(parts, "; ")
end

local function cd(p)
  vim.cmd("silent! %bwipeout!")
  vim.cmd.cd(vim.fn.fnameescape(p.path))
  if p.open then
    vim.cmd.edit(vim.fn.fnameescape(p.open))
  end
end

local function tab(p)
  vim.cmd.tabnew()
  vim.cmd.tcd(vim.fn.fnameescape(p.path))
  if p.open then
    vim.cmd.edit(vim.fn.fnameescape(p.open))
  end
end

---@param p SwarmProject
---@param how string|function|nil
function M.open(p, how)
  how = how or config.options.open
  write_cwd_file(p.path)
  if type(how) == "function" then
    return how(p)
  end
  if how == "tab" then
    return tab(p)
  end
  -- `p.discard`: the user already chose to drop unsaved changes (preflight).
  if not p.discard and not handle_unsaved() then
    vim.notify(("swarm: created %s, staying here"):format(vim.fn.fnamemodify(p.path, ":~")), vim.log.levels.INFO)
    return
  end
  if how == "restart" and M.can_restart() then
    -- Changes are saved or deliberately discarded by now, and terminal jobs
    -- would block a plain :qall.
    vim.cmd("restart! +qall! lua " .. M.arrival(p))
    return
  end
  cd(p)
  vim.notify(("Created %s (%s)"):format(p.name, p.template.name), vim.log.levels.INFO, { title = "swarm" })
end

return M
