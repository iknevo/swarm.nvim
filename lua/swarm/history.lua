-- Remembers recently used locations and the last package manager.
local M = {}

local function file()
  return vim.fn.stdpath("data") .. "/swarm/history.json"
end

function M.read()
  local f = io.open(file(), "r")
  if not f then
    return { locations = {}, templates = {} }
  end
  local text = f:read("*a")
  f:close()
  local ok, data = pcall(vim.json.decode, text)
  if not ok or type(data) ~= "table" then
    return { locations = {}, templates = {} }
  end
  data.locations = type(data.locations) == "table" and data.locations or {}
  data.templates = type(data.templates) == "table" and data.templates or {}
  return data
end

--- Most recent first, without duplicates, at most `limit`.
local function push(list, value, limit)
  local out = { value }
  for _, v in ipairs(list or {}) do
    if v ~= value and #out < limit then
      out[#out + 1] = v
    end
  end
  return out
end

---@param e { location: string, pm?: string, template?: string }
---@param limit integer how many locations to keep
function M.add(e, limit)
  local data = M.read()
  data.locations = limit > 0 and push(data.locations, e.location, limit) or {}
  data.pm = e.pm or data.pm
  if e.template then
    data.templates = push(data.templates, e.template, 10)
  end
  vim.fn.mkdir(vim.fs.dirname(file()), "p")
  local f = io.open(file(), "w")
  if f then
    f:write(vim.json.encode(data))
    f:close()
  end
end

return M
