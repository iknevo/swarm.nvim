-- Highlight groups, derived from the current colorscheme so they always fit.
-- All are set with `default = true`: define them yourself to override.
local M = {}

local api = vim.api

local function attr(name, key)
  local ok, hl = pcall(api.nvim_get_hl, 0, { name = name, link = false })
  return ok and hl and hl[key] or nil
end

local function set(name, val)
  val.default = true
  api.nvim_set_hl(0, name, val)
end

function M.setup()
  local accent = attr("Title", "fg") or attr("Function", "fg")
  set("SwarmNormal", { link = "NormalFloat" })
  set("SwarmBorder", { link = "FloatBorder" })
  set("SwarmTitle", { fg = accent, bold = true })
  set("SwarmFooter", { link = "Comment" })
  set("SwarmPrompt", { fg = accent })
  set("SwarmPlaceholder", { link = "Comment" })
  set("SwarmCrumb", { link = "Comment" })
  set("SwarmSelected", { link = "CursorLine" })
  set("SwarmCategory", { fg = accent, bold = true })
  set("SwarmText", { link = "NormalFloat" })
  set("SwarmMuted", { link = "Comment" })
  set("SwarmMatch", { fg = attr("Special", "fg") or attr("Search", "bg"), bold = true })
  set("SwarmPath", { link = "Directory" })
  set("SwarmError", { link = "DiagnosticError" })
  set("SwarmWarn", { link = "DiagnosticWarn" })
  set("SwarmOk", { link = "DiagnosticOk" })
  set("SwarmIcon", { fg = accent })
end

--- Highlight group for an icon: a brand color, or the accent.
---@param key string unique key, e.g. the template id
---@param color string|nil "#rrggbb" or a highlight group name
function M.icon(key, color)
  if not color then
    return "SwarmIcon"
  end
  local name = "SwarmIcon_" .. key:gsub("[^%w]", "_")
  if color:sub(1, 1) == "#" then
    set(name, { fg = color })
  else
    set(name, { link = color })
  end
  return name
end

local augroup = api.nvim_create_augroup("swarm.hl", { clear = true })
api.nvim_create_autocmd("ColorScheme", { group = augroup, callback = M.setup })

return M
